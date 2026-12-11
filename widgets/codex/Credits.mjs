export function expiryLevel(credit, now) {
    if (credit.expiresAt == null)
        return 0;
    const days = (credit.expiresAt * 1000 - now.getTime()) / (24 * 60 * 60 * 1000);
    if (days <= 0 || days > 3)
        return 0;
    return days <= 1 ? 2 : 1;
}
