export function level(value, warning, critical) {
    return value >= critical ? 2 : value >= warning ? 1 : 0;
}

export function usageStats(history) {
    const values = history.filter(point => point.value !== null).map(point => point.value);
    if (values.length === 0)
        return null;
    return {
        average: values.reduce((sum, value) => sum + value, 0) / values.length,
        peak: Math.max(...values)
    };
}

export function record(history, values) {
    const time = Date.now();
    return history.filter(point => point.time >= time - 60000).concat(Object.assign({
        time
    }, values));
}
