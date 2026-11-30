<?php

namespace tests\unit;

use app\models\AuditLog;
use app\modules\dashboard\widgets\RecentActivityPanel;
use tests\DbTestCase;
use Yii;
use yii\helpers\Url;

/** The dashboard's Recent activity panel: which records it lists */
class RecentActivityPanelTest extends DbTestCase
{
    public function testListsEditedRecordsButNotScheduledPulls(): void
    {
        Yii::$app->params['dashboard.activityLimit'] = 50;
        $entries = [
            'control' => 'CTL-9001 · Activity control', 'supplier' => 'SUP-9001 · Activity supplier',
            'action' => 'ACT-9001 · Activity action', 'report' => 'REP-9001 · Activity report',
            'risk' => 'RSK-9001 · Activity risk',
            'cloud_asset' => 'CA-9001 · Synced asset', 'edge-finding' => 'EDG-9001 · Pulled finding', 'threat-story' => 'Pulled story',
        ];
        foreach ($entries as $type => $label) {
            AuditLog::record($type, 9001, $label, 'update', ['title' => ['a', 'b']]);
        }
        $html = RecentActivityPanel::widget();
        foreach (['CTL-9001', 'SUP-9001', 'ACT-9001', 'REP-9001', 'RSK-9001'] as $ref) {
            $this->assertStringContainsString($ref, $html);
        }
        $this->assertStringContainsString('href="' . Url::to(['/action/action/view', 'id' => 9001]) . '"', $html);
        foreach (['CA-9001', 'EDG-9001', 'Pulled story'] as $ref) {
            $this->assertStringNotContainsString($ref, $html, "$ref is from a scheduled pull");
        }
    }
}
