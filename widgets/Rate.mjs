export function format(bytesPerSecond) {
    if (bytesPerSecond >= 1000000)
        return (bytesPerSecond / 1000000).toFixed(1) + " MB/s";
    return (bytesPerSecond / 1000).toFixed(1) + " KB/s";
}
