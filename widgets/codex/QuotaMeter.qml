import QtQuick
import qs.components

ProgressBar {
    required property var quota
    required property date now

    value: quota ? 1 - quota.usedPercent / 100 : 0
    level: quota?.usedPercent >= 90 ? 2 : quota?.usedPercent >= 75 ? 1 : 0
    tickPosition: {
        if (quota?.resetsAt == null || !(quota.windowDurationMins > 0))
            return -1;
        const remaining = quota.resetsAt * 1000 - now.getTime();
        return Math.max(0, Math.min(1, remaining / (quota.windowDurationMins * 60000)));
    }
}
