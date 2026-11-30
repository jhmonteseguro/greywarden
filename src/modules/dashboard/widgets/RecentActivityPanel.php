<?php

namespace app\modules\dashboard\widgets;

use app\components\Rbac;
use app\models\AuditLog;
use Yii;
use yii\helpers\Html;

/** Recent changes to domain records, from the audit log. */
class RecentActivityPanel extends PanelWidget
{
    /**
     * Records people create and edit. Records written by the scheduled pulls and syncs (cloud assets,
     * edge findings, Threat Watch) are left out: they would push everything else off the panel.
     */
    public const ENTITY_TYPES = ['risk', 'control', 'decision', 'incident', 'action', 'supplier', 'device', 'report', 'blocklist'];

    public string $title = 'Recent activity';
    public string $icon = 'activity';
    public string $key = 'activity';

    protected function renderTools(): string
    {
        return Rbac::can(Rbac::PERM_AUDIT) ? Html::a('Full audit log', ['/admin/audit/index'], ['class' => 'gw-panel__link']) : '';
    }

    protected function renderBody(): string
    {
        $entries = AuditLog::find()
            ->where(['entity_type' => self::ENTITY_TYPES])
            ->orderBy(['id' => SORT_DESC])
            ->limit((int) (Yii::$app->params['dashboard.activityLimit'] ?? 12))
            ->all();
        return $this->render('activity', ['entries' => $entries]);
    }
}
