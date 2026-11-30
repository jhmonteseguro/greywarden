<?php

namespace app\commands;

use app\modules\cloud\components\CloudflareZones;
use app\modules\cloud\components\CloudImporter;
use app\modules\intel\components\Cloudflare;
use app\modules\intel\components\edge\EdgePuller;
use app\modules\intel\components\edge\EdgeSettings;
use app\modules\intel\models\BlocklistEntry;
use app\modules\threat\components\ThreatPuller;
use app\modules\threat\components\ThreatSettings;
use RuntimeException;
use Yii;
use yii\console\Controller;
use yii\console\ExitCode;
use yii\db\Connection;
use yii\db\Exception as DbException;

/**
 * Greywarden's scheduled jobs, run by the `scheduler` container (docker-compose.yml),
 * so no host crontab is needed:
 *
 *   edge-pull       every EDGE_PULL_INTERVAL minutes (default 15, 0 = off): Cloudflare traffic → edge findings
 *                   (each pull also takes expired blocks out of Cloudflare)
 *   expire-blocks   hourly, only when edge pulls are off: expired blocks out of Cloudflare
 *   threat-pull     every THREAT_PULL_INTERVAL minutes (default 15, 0 = off): news sources that are due → Threat Watch
 *   cloudflare-sync every CLOUDFLARE_SYNC_INTERVAL minutes (default 15, 0 = off): Cloudflare zones and their
 *                   configuration → Cloud Inventory (findings, and "Configuration changed" in the zone's History)
 *
 * Jobs that need Cloudflare are skipped while it is not configured. Each job runs on
 * its own; a failure is logged and the loop carries on.
 *
 *   php yii schedule/run              # the loop (the container's command)
 *   php yii schedule/run --once=1     # run what is due once and exit
 *   php yii schedule/status           # the jobs, their interval and whether they are on
 */
class ScheduleController extends Controller
{
    public $defaultAction = 'status';

    /** @var bool run the due jobs once and exit */
    public $once = false;

    /** @var array<string, int> job => when it last started (unix time) */
    private array $lastRun = [];

    /** @var callable(int): mixed waits between database checks at start-up (tests replace it) */
    public $sleep = 'sleep';

    /** Seconds between database checks at start-up, and how many checks before giving up */
    public const DB_WAIT_STEP = 5;
    public const DB_WAIT_TRIES = 24;

    public function options($actionID): array
    {
        return array_merge(parent::options($actionID), $actionID === 'run' ? ['once'] : []);
    }

    /**
     * @return array<string, array{interval: int, off: ?string, run: callable}> job => interval in minutes, why it is off (null = on), what it does
     */
    public function jobs(): array
    {
        $edge = EdgeSettings::pullInterval();
        $cloudflare = Cloudflare::isConfigured() ? null : 'Cloudflare is not configured';
        $threat = ThreatSettings::pullInterval();
        $zones = CloudflareZones::syncInterval();
        return [
            'edge-pull' => ['interval' => $edge, 'off' => $cloudflare ?? ($edge === 0 ? 'EDGE_PULL_INTERVAL=0' : null), 'run' => fn() => $this->edgePull()],
            'expire-blocks' => ['interval' => 60, 'off' => $cloudflare ?? ($edge > 0 ? 'every edge pull does it' : null), 'run' => fn() => $this->expireBlocks()],
            'threat-pull' => ['interval' => $threat, 'off' => $threat === 0 ? 'THREAT_PULL_INTERVAL=0' : null, 'run' => fn() => $this->threatPull()],
            'cloudflare-sync' => ['interval' => $zones, 'off' => !Cloudflare::hasToken() ? 'no CLOUDFLARE_API_TOKEN' : ($zones === 0 ? 'CLOUDFLARE_SYNC_INTERVAL=0' : null),
                'run' => fn() => $this->cloudflareSync()],
        ];
    }

    public function actionRun(): int
    {
        $this->waitForDatabase(Yii::$app->db);
        $this->log('Scheduler started. ' . $this->summary());
        while (true) {
            $this->tick(time());
            if ($this->once) {
                return ExitCode::OK;
            }
            // Wake at the start of the next minute
            sleep(60 - time() % 60);
        }
    }

    public function actionStatus(): int
    {
        $this->stdout($this->summary() . "\n");
        return ExitCode::OK;
    }

    /**
     * Waits until the database accepts connections. After a host reboot Docker starts every
     * container at once, without waiting for MariaDB to be healthy (depends_on only applies to
     * `docker compose up`), so the first jobs would otherwise fail with "Connection refused".
     * Gives up after DB_WAIT_TRIES checks and carries on: the jobs then log their own errors.
     */
    public function waitForDatabase(Connection $db): bool
    {
        for ($try = 1; ; $try++) {
            try {
                $db->open();
                if ($try > 1) {
                    $this->log('The database is ready.');
                }
                return true;
            } catch (DbException $e) {
                $db->close();
                if ($try === 1) {
                    $this->log('Waiting for the database: ' . $e->getMessage());
                }
                if ($try >= self::DB_WAIT_TRIES) {
                    $this->log(sprintf('The database did not answer after %d seconds; starting anyway.', self::DB_WAIT_STEP * self::DB_WAIT_TRIES));
                    return false;
                }
                ($this->sleep)(self::DB_WAIT_STEP);
            }
        }
    }

    /**
     * Runs the jobs that are due at $now.
     * @return string[] the jobs that ran
     */
    public function tick(int $now): array
    {
        $ran = [];
        foreach ($this->jobs() as $name => $job) {
            if ($job['off'] !== null) {
                continue;
            }
            // 30 seconds' slack, so a tick that wakes a little late still counts
            if (isset($this->lastRun[$name]) && $now - $this->lastRun[$name] < $job['interval'] * 60 - 30) {
                continue;
            }
            $this->lastRun[$name] = $now;
            $ran[] = $name;
            try {
                ($job['run'])();
            } catch (\Throwable $e) {
                Yii::error("Scheduled job $name failed: $e", __METHOD__);
                $this->log("$name failed: " . $e->getMessage());
            } finally {
                Yii::getLogger()->flush(true);
                if (!$this->once) {
                    // A long-running process: reconnect next time rather than keep an idle connection
                    Yii::$app->db->close();
                }
            }
        }
        return $ran;
    }

    private function edgePull(): void
    {
        try {
            $pull = (new EdgePuller())->run();
        } catch (RuntimeException $e) {
            $this->log('edge-pull skipped: ' . $e->getMessage());
            return;
        }
        $this->log($pull->getIsError()
            ? 'edge-pull failed: ' . $pull->message
            : trim(sprintf('edge-pull %s → %s: %d requests from %d addresses, %d new, %d updated. %s',
                $pull->window_start, $pull->window_end, $pull->requests, $pull->ips, $pull->findings_new, $pull->findings_updated, (string) $pull->message)));
    }

    private function threatPull(): void
    {
        try {
            $pull = (new ThreatPuller())->run();
        } catch (RuntimeException $e) {
            $this->log('threat-pull skipped: ' . $e->getMessage());
            return;
        }
        $this->log(trim(sprintf('threat-pull %s: %d sources read, %d failed, %d new articles, %d new stories, %d CVEs enriched. %s',
            $pull->status, $pull->sources_read, $pull->sources_failed, $pull->articles_new, $pull->stories_new, $pull->cves_enriched, (string) $pull->message)));
    }

    private function cloudflareSync(): void
    {
        try {
            $records = CloudflareZones::records();
        } catch (RuntimeException $e) {
            $this->log('cloudflare-sync skipped: ' . $e->getMessage());
            return;
        }
        $importer = new CloudImporter(date('Y-m-d H:i:s'));
        $tx = Yii::$app->db->beginTransaction();
        try {
            $results = $importer->import($records, sprintf('Synced from Cloudflare on %s.', date('Y-m-d')));
            $tx->commit();
        } catch (\Throwable $e) {
            $tx->rollBack();
            throw $e;
        }
        $counts = array_count_values(array_column($results, 'action'));
        $changes = [];
        foreach ($results as $r) {
            foreach ($r['config_changes'] ?? [] as $setting => [$old, $new]) {
                $changes[] = sprintf('%s %s: %s → %s', $r['asset']->name, $setting, $old ?? '(none)', $new ?? '(removed)');
            }
        }
        if (($counts[CloudImporter::CREATED] ?? 0) + ($counts[CloudImporter::UPDATED] ?? 0) > 0) {
            Yii::$app->cache->flush();
        }
        // Quiet when nothing changed: the job runs every few minutes
        $failed = array_filter($results, static fn($r) => $r['action'] === CloudImporter::FAILED);
        if (!$changes && !$failed && !CloudflareZones::$warnings && !($counts[CloudImporter::CREATED] ?? 0) && !($counts[CloudImporter::UPDATED] ?? 0)) {
            return;
        }
        $this->log(trim(sprintf('cloudflare-sync: %d zone(s), %d new, %d updated, %d failed.%s%s%s', count($results), $counts[CloudImporter::CREATED] ?? 0,
            $counts[CloudImporter::UPDATED] ?? 0, count($failed),
            $changes ? ' Changed: ' . implode('; ', $changes) . '.' : '',
            $failed ? ' Failed: ' . implode('; ', array_merge(...array_column($failed, 'errors'))) . '.' : '',
            CloudflareZones::$warnings ? ' ' . implode(' ', CloudflareZones::$warnings) : '')));
    }

    private function expireBlocks(): void
    {
        $result = BlocklistEntry::removeExpiredFromCloudflare();
        if ($result['removed']) {
            $this->log('expire-blocks: taken out of Cloudflare: ' . implode(', ', $result['removed']));
        }
        foreach ($result['failed'] as $ref => $error) {
            $this->log("expire-blocks: $ref: $error");
        }
    }

    private function summary(): string
    {
        $parts = [];
        foreach ($this->jobs() as $name => $job) {
            $parts[] = $job['off'] !== null ? "$name off ({$job['off']})" : sprintf('%s every %d min', $name, $job['interval']);
        }
        return 'Jobs: ' . implode('; ', $parts) . '.';
    }

    private function log(string $line): void
    {
        $this->stdout(sprintf("[%s] %s\n", date('Y-m-d H:i:s'), $line));
    }
}
