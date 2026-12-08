const within = (v, min, max) => Number.isFinite(v) && v >= min && v <= max;
const triplet = (v, min, max) => Array.isArray(v) && v.length === 3 && v.every(n => within(n, min, max));

export function decodeRoom(hash) {
    const code = new URLSearchParams(hash.replace(/^#/, '')).get('room');
    if (!code || code.length > 16000 || !/^[A-Za-z0-9_-]+$/.test(code)) throw Error('room');
    const raw = atob(code.replaceAll('-', '+').replaceAll('_', '/'));
    const value = JSON.parse(new TextDecoder().decode(Uint8Array.from(raw, c => c.charCodeAt(0))));
    if (!value || value.version !== 1 || !within(value.width, .5, 100) || !within(value.depth, .5, 100) ||
        !Array.isArray(value.placements) || value.placements.length > 60 || !value.models ||
        typeof value.models !== 'object' || Array.isArray(value.models) || Object.keys(value.models).length > 12) throw Error('layout');
    if (value.route == null) value.route = [];
    if (!Array.isArray(value.route) || value.route.length > 30 ||
        value.route.some(p => !p || !within(p.x, -value.width / 2, value.width / 2) ||
                             !within(p.z, -value.depth / 2, value.depth / 2))) throw Error('route');
    for (const item of value.placements) {
        if (!item || typeof item.sku !== 'string' || !Object.hasOwn(value.models, item.sku) ||
            !within(item.xMeters, -value.width / 2, value.width / 2) ||
            !within(item.zMeters, -value.depth / 2, value.depth / 2) || !Number.isFinite(item.rotationDegrees)) throw Error('item');
        const parts = value.models[item.sku];
        if (!Array.isArray(parts) || !parts.length || parts.length > 48 || parts.some(p => !p ||
            !triplet(p.size, .001, 10) || !triplet(p.center, -10, 10) || !triplet(p.color, 0, 1) ||
            !within(p.radius, 0, .5) || typeof p.cylinder !== 'boolean')) throw Error('geometry');
    }
    return value;
}
