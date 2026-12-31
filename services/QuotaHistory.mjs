const minute = 60000;
const recentMinutes = 15;
const priorPeriods = 10;
// Allow one missed five-minute poll before breaking the line.
const gap = 12 * minute;

function sameCycle(a, b) {
    // Initial and concurrent snapshots sometimes disagree by over a minute.
    return Math.abs(a.reset - b.reset) <= 120;
}

export function connected(a, b) {
    return sameCycle(a, b) && b.time - a.time <= gap;
}

export function record(history, owner, limits, time) {
    if (history?.owner !== owner)
        history = { owner };
    for (const window of [limits.primary, limits.secondary]) {
        if (!window)
            continue;
        const key = window.windowDurationMins;
        const points = Array.isArray(history[key]) ? history[key] : [];
        const next = append(points, window, time);
        if (next !== points)
            history = Object.assign({}, history, { [key]: next });
    }
    return history;
}

function append(history, window, time) {
    const { usedPercent, resetsAt, windowDurationMins } = window;
    if (!Number.isFinite(usedPercent) || !Number.isFinite(resetsAt) || !(windowDurationMins > 0))
        return history;
    const point = { time, left: 100 - usedPercent, reset: resetsAt };
    // Ignore repeated notifications, but keep the five-minute polling heartbeat.
    const latest = history[history.length - 1];
    if (latest && latest.left === point.left && sameCycle(latest, point) && time >= latest.time && time - latest.time < 4 * minute)
        return history;
    const cutoff = time - 30 * 86400000;
    const points = history.filter(p => p && p.time >= cutoff && p.time < time);
    points.push(point);
    return points;
}

// A late notification may still belong to a previous reset period.
export function periods(points) {
    const groups = [];
    for (const point of points) {
        let group = groups[groups.length - 1];
        if (!group || !sameCycle(group, point)) {
            group = groups.find(g => sameCycle(g, point));
            if (!group) {
                group = { reset: point.reset, points: [] };
                groups.push(group);
            }
        }
        group.points.push(point);
    }
    return groups.sort((a, b) => a.points[a.points.length - 1].time - b.points[b.points.length - 1].time);
}

// Suppress only short, confirmed reversals. Keep the raw samples for inspection.
export function smooth(points) {
    const result = points.slice();
    for (let i = 1; i < points.length; ++i) {
        const base = points[i - 1];
        if (points[i].left <= base.left)
            continue;
        for (let j = i; j < points.length; ++j) {
            const p = points[j];
            if (p.time - base.time > 90000 || !sameCycle(base, p) || p.left > base.left + 2)
                break;
            if (p.left <= base.left) {
                for (let k = i; k < j; ++k)
                    result[k] = Object.assign({}, points[k], { left: base.left, raw: points[k].left });
                i = j;
                break;
            }
        }
    }
    return result;
}

export function summary(points) {
    if (points.length < 2)
        return null;
    const start = points[0];
    const end = points[points.length - 1];
    const elapsed = (end.time - start.time) / minute;
    const drop = start.left - end.left;
    return { start, end, elapsed, drop, rate: drop / elapsed };
}

export function recent(points, minutes, now) {
    const end = points[points.length - 1];
    if (!end)
        return null;
    const cutoff = Math.max(now ?? end.time, end.time) - minutes * minute;
    let start = end;
    for (let i = points.length - 2; i >= 0; --i) {
        const p = points[i];
        if (!connected(p, start) || p.time < cutoff)
            break;
        start = p;
    }
    return start === end ? null : summary([start, end]);
}

// Live readings take precedence. Use rollout snapshots before tracking began
// and during long gaps, without duplicating notifications near a live point.
export function combine(live, archive) {
    if (!archive?.length)
        return live;
    const result = [];
    let index = 0;
    for (const point of archive) {
        while (index < live.length && live[index].time < point.time)
            result.push(live[index++]);
        const before = live[index - 1];
        const after = live[index];
        if ((!before || !after || after.time - before.time > gap) &&
            (!after || after.time - point.time > 2000) && (!before || point.time - before.time > 2000))
            result.push(point);
    }
    return result.concat(live.slice(index));
}

export function level(drop) {
    return drop >= 15 ? 2 : drop >= 5 ? 1 : 0;
}

export function barDrop(points, now) {
    const end = points[points.length - 1];
    if (!end || now - end.time > gap || end.reset * 1000 <= now)
        return 0;
    return recent(points, recentMinutes, now)?.drop ?? 0;
}

export function windowLabel(minutes) {
    if (minutes === 300)
        return "5-hour";
    if (minutes === 10080)
        return "Weekly";
    return minutes == null ? "--" : minutes + "m";
}

export function bucketMinutes(span) {
    const hours = span / (60 * minute);
    return hours > 60 ? 180 : hours > 24 ? 60 : hours > 6 ? 30 : 5;
}

// Assign each observed change to the bucket in which it was reported.
// Use the same boundaries for the columns and the selected token interval.
export function buckets(points, minutes) {
    if (points.length < 2)
        return [];
    const size = minutes * minute;
    const start = points[0].time;
    const end = points[points.length - 1].time;
    const result = [];
    let i = 0;
    for (let t = start; t < end; t += size) {
        const until = Math.min(t + size, end);
        const left = points[i].left;
        let partial = false;
        let observed = 0;
        let baseline = left;
        const first = i;
        while (i + 1 < points.length && points[i + 1].time <= until) {
            if (!connected(points[i], points[i + 1])) {
                partial = true;
                observed += Math.max(0, baseline - points[i].left);
                baseline = points[i + 1].left;
            }
            ++i;
        }
        observed += Math.max(0, baseline - points[i].left);
        if (until - points[i].time > gap)
            partial = true;
        result.push({
            start: { time: t, left },
            end: { time: until, left: points[i].left },
            partial,
            drop: partial && first === i ? null : observed
        });
    }
    return result;
}

export function peak(points, minutes = recentMinutes) {
    let best = null;
    let first = 0;
    for (let i = 1; i < points.length; ++i) {
        if (!connected(points[i - 1], points[i]))
            first = i;
        while (points[i].time - points[first].time > minutes * minute)
            first++;
        const drop = points[first].left - points[i].left;
        if (drop > (best?.drop ?? 0))
            best = { start: points[first], end: points[i], drop };
    }
    return best;
}

// Both chart hover and period comparisons choose the later sample on ties.
export function nearest(points, time) {
    let low = 0;
    let high = points.length;
    while (low < high) {
        const mid = Math.floor((low + high) / 2);
        if (points[mid].time <= time)
            low = mid + 1;
        else
            high = mid;
    }
    const before = points[low - 1];
    const after = points[low];
    if (!before || !after)
        return before ?? after;
    return time - before.time < after.time - time ? before : after;
}

export function priorPeak(periods, page) {
    let best = null;
    for (let i = Math.max(0, page - priorPeriods); i < page; ++i) {
        const candidate = peak(smooth(periods[i].points));
        if (candidate && (!best || candidate.drop > best.drop))
            best = candidate;
    }
    return best;
}

// Live quota pace and local activity use different lookbacks for weekly limits.
// SQL uses (start, end], including the first sample only for a complete period.
export function quotaSummary(points, range, live, weekly) {
    if (range)
        return summary(range);
    return live ? recent(points, weekly ? 1440 : recentMinutes) : summary(points);
}

export function activityRange(points, range, live, now) {
    if (range)
        return [range[0].time, range[1].time];
    if (!live && points.length)
        return [points[0].time - 1, points[points.length - 1].time];
    return [now - recentMinutes * minute, now];
}

export function hasPace(stats, realtime, weekly, now) {
    if (!stats || stats.drop < 0)
        return false;
    if (!realtime)
        return true;
    return stats.elapsed >= (weekly ? 60 : 2) && stats.drop > 0 && now - stats.end.time < gap;
}

// Compare at equal time before reset, ignoring periods without a nearby sample.
export function comparison(periods, page, end, weekly) {
    if (!end)
        return null;
    const values = [];
    const tolerance = (weekly ? 60 : 5) * minute;
    for (let i = page - 1; i >= 0 && values.length < priorPeriods; --i) {
        const period = periods[i];
        const time = end.time + (period.reset - end.reset) * 1000;
        const sample = nearest(period.points, time);
        if (Math.abs(sample.time - time) <= tolerance)
            values.push(100 - sample.left);
    }
    if (!values.length)
        return null;
    const average = values.reduce((a, b) => a + b, 0) / values.length;
    return { average, count: values.length, ratio: average > 0 ? (100 - end.left) / average : null };
}
