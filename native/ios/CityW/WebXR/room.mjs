import { decodeRoom } from './layout.mjs';

const status = document.querySelector('#status');
try { await openRoom(decodeRoom(location.hash)); }
catch (error) {
    status.textContent = 'تعذّر فتح الغرفة. تأكد من الرابط والاتصال وحاول مرة ثانية.';
    console.error(error);
}

async function openRoom(room) {
    const [T, { OrbitControls }, { RoundedBoxGeometry }] = await Promise.all([
        import('three'), import('three/addons/controls/OrbitControls.js'),
        import('three/addons/geometries/RoundedBoxGeometry.js')
    ]);
    const scene = new T.Scene();
    scene.background = new T.Color('#f5f3ee');
    scene.add(new T.HemisphereLight('#fff8e9', '#888e8d', 2.4));
    const light = new T.DirectionalLight('#fff8f4', 2.2);
    light.position.set(4, 5, 3);
    scene.add(light);
    const mesh = (size, pos, color, radius = 0, cylinder = false) => {
        const geometry = cylinder
            ? new T.CylinderGeometry(size[0] / 2, size[0] / 2, size[1], 40)
            : radius ? new RoundedBoxGeometry(...size, 2, radius) : new T.BoxGeometry(...size);
        const result = new T.Mesh(geometry, new T.MeshStandardMaterial({
            color: Array.isArray(color) ? new T.Color().setRGB(...color, T.SRGBColorSpace) : color,
            roughness: .8
        }));
        result.position.fromArray(pos);
        return result;
    };
    const { width, depth } = room;
    const model = new T.Group();
    model.add(mesh([width, .08, depth], [0, -.04, 0], '#b69370'));
    model.add(mesh([width, 2.6, .08], [0, 1.3, -depth / 2 - .04], '#e6ded2'));
    model.add(mesh([.08, 2.6, depth], [-width / 2 - .04, 1.3, 0], '#eee9e0'));
    const templates = new Map();
    for (const item of room.placements) {
        if (!templates.has(item.sku)) {
            const group = new T.Group();
            for (const p of room.models[item.sku]) group.add(mesh(p.size, p.center, p.color, p.radius, p.cylinder));
            templates.set(item.sku, group);
        }
        const placed = templates.get(item.sku).clone();
        placed.position.set(item.xMeters, 0, item.zMeters);
        placed.rotation.y = T.MathUtils.degToRad(item.rotationDegrees % 360);
        model.add(placed);
    }
    const path = new T.Group();
    path.name = 'CityW floor route';
    for (const [index, p] of room.route.entries()) {
        const endpoint = index === 0 || index === room.route.length - 1;
        const marker = mesh([.13, .04, .13], [p.x, .026, p.z],
                            endpoint ? '#178c82' : '#248c87', 0, true);
        marker.name = index === 0 ? 'Route start' : index === room.route.length - 1 ? 'Route end' : 'Waypoint ' + index;
        path.add(marker);
        if (index === 0) continue;
        const previous = room.route[index - 1];
        const dx = p.x - previous.x, dz = p.z - previous.z;
        const length = Math.hypot(dx, dz);
        if (length > 0.001) {
            const line = mesh([length, .012, .035],
                              [(p.x + previous.x) / 2, .014, (p.z + previous.z) / 2], '#248c87');
            line.rotation.y = Math.atan2(-dz, dx);
            path.add(line);
        }
    }
    model.add(path);
    scene.add(model);
    bindExport(model, status);
    const span = Math.max(width, depth);
    const target = document.querySelector('#preview');
    const camera = new T.PerspectiveCamera(46, 1, .03, 400);
    camera.position.set(span * .85, span, span * 1.2);
    const renderer = new T.WebGLRenderer({ antialias: true });
    renderer.setPixelRatio(Math.min(devicePixelRatio, 2));
    renderer.xr.enabled = true;
    renderer.xr.setReferenceSpaceType('local-floor');
    target.append(renderer.domElement);
    const controls = new OrbitControls(camera, renderer.domElement);
    controls.update();
    const resize = () => {
        renderer.setSize(target.clientWidth, target.clientHeight);
        camera.aspect = target.clientWidth / target.clientHeight;
        camera.updateProjectionMatrix();
    };
    new ResizeObserver(resize).observe(target);
    resize();
    renderer.setAnimationLoop(() => renderer.render(scene, camera));
    status.textContent = `${width} × ${depth} م · ${room.placements.length} قطعة`;

    if (!await navigator.xr?.isSessionSupported('immersive-vr').catch(() => false)) return;
    const button = document.querySelector('#enter');
    button.hidden = false;
    button.addEventListener('click', async () => {
        button.disabled = true;
        try {
            const session = await navigator.xr.requestSession('immersive-vr', { requiredFeatures: ['local-floor'] });
            // Start inside the room, facing the back wall with floor-level tracking.
            model.position.z = -Math.max(0, depth / 2 - .65);
            session.addEventListener('end', () => {
                model.position.z = 0;
                button.disabled = false;
            }, { once: true });
            try { await renderer.xr.setSession(session); }
            catch (error) { await session.end(); throw error; }
        } catch {
            model.position.z = 0;
            status.textContent = 'تعذّر تشغيل VR. جرّب فتح الرابط في PICO Browser.';
            button.disabled = false;
        }
    });
}


function bindExport(model, status) {
    const button = document.querySelector('#export');
    button.hidden = false;
    button.addEventListener('click', async () => {
        button.disabled = true;
        try {
            const { GLTFExporter } = await import('three/addons/exporters/GLTFExporter.js');
            const snapshot = model.clone();
            snapshot.position.set(0, 0, 0);
            const bytes = await new GLTFExporter().parseAsync(snapshot, { binary: true });
            const url = URL.createObjectURL(new Blob([bytes], { type: 'model/gltf-binary' }));
            const download = document.createElement('a');
            download.href = url;
            download.download = 'CityW-Room.glb';
            download.click();
            setTimeout(() => URL.revokeObjectURL(url), 30000);
        } catch (error) {
            status.textContent = 'تعذّر تصدير الغرفة. حاول مرة ثانية.';
            console.error(error);
        } finally { button.disabled = false; }
    });
}
