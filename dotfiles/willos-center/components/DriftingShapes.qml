pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import qs.services

// Formas "Material" flutuando devagar ao fundo (no espírito do fundo da aba
// Mídia do dashboard do Caelestia). A geometria de cada forma é gerada uma vez;
// a animação só mexe em posição e rotação, então custa quase nada.
Item {
    id: root

    property int count: 14
    property real minSize: 34
    property real maxSize: 130
    property real minSpeed: 5
    property real maxSpeed: 16
    property real maxRotSpeed: 10
    property bool running: true

    property list<color> colours: [Theme.primary, Theme.tertiary, Theme.fgPrimaryContainer, Theme.secondaryContainer]
    property list<real> opacities: Theme.light ? [0.22, 0.2, 0.1, 0.3] : [0.1, 0.1, 0.05, 0.22]

    // Raio em função do ângulo: [lobos, profundidade dos lobos].
    readonly property var shapePool: [
        [0, 0],      // círculo
        [4, 0.09],   // cookie 4
        [6, 0.07],   // cookie 6
        [7, 0.07],   // cookie 7
        [9, 0.06],   // cookie 9
        [12, 0.05],  // cookie 12
        [8, 0.14],   // sol
        [16, 0.06],  // explosão suave
        [3, 0.12],   // triângulo arredondado
        [5, 0.08],   // pentágono suave
        [2, 0.18]    // oval
    ]

    function rand(min: real, max: real): real {
        return min + Math.random() * (max - min);
    }

    function signedRand(min: real, max: real): real {
        return rand(min, max) * (Math.random() < 0.5 ? -1 : 1);
    }

    function shapePath(size: real, spec: var): string {
        const [lobes, depth] = spec;
        const c = size / 2;
        const base = c / (1 + depth);
        const steps = 96;
        let d = "";
        for (let i = 0; i <= steps; i++) {
            const a = i / steps * Math.PI * 2;
            const r = base * (1 + depth * Math.cos(lobes * a));
            d += `${i ? "L" : "M"} ${(c + r * Math.cos(a)).toFixed(2)} ${(c + r * Math.sin(a)).toFixed(2)} `;
        }
        return d + "Z";
    }

    clip: true
    Component.onCompleted: shapes.model = count

    Repeater {
        id: shapes

        DriftingShape {}
    }

    FrameAnimation {
        running: root.running && root.visible && root.width > 0 && root.height > 0
        onTriggered: {
            const dt = frameTime;
            for (let i = 0; i < shapes.count; i++) {
                const s = shapes.itemAt(i);
                if (!s)
                    continue;

                s.x += s.vx * dt;
                s.y += s.vy * dt;
                s.rotation += s.vr * dt;

                if (s.x + s.width < 0)
                    s.x = root.width;
                else if (s.x > root.width)
                    s.x = -s.width;

                if (s.y + s.height < 0)
                    s.y = root.height;
                else if (s.y > root.height)
                    s.y = -s.height;
            }
        }
    }

    component DriftingShape: Shape {
        id: shape

        required property int index

        readonly property real size: root.minSize + (index / Math.max(1, root.count - 1)) * (root.maxSize - root.minSize)
        readonly property int colourIdx: Math.floor(Math.random() * root.colours.length)
        property real vx: root.signedRand(root.minSpeed, root.maxSpeed)
        property real vy: root.signedRand(root.minSpeed, root.maxSpeed)
        property real vr: root.signedRand(2, root.maxRotSpeed)

        width: size
        height: size
        rotation: root.rand(0, 360)
        preferredRendererType: Shape.CurveRenderer
        opacity: root.opacities[colourIdx]

        Component.onCompleted: {
            x = root.rand(-size / 2, root.width - size / 2);
            y = root.rand(-size / 2, root.height - size / 2);
        }

        Behavior on opacity {
            NumberAnimation { duration: 600 }
        }

        ShapePath {
            fillColor: root.colours[shape.colourIdx]
            strokeColor: "transparent"

            Behavior on fillColor {
                ColorAnimation { duration: Theme.anim * 2 }
            }

            PathSvg {
                path: root.shapePath(shape.size, root.shapePool[Math.floor(Math.random() * root.shapePool.length)])
            }
        }
    }
}
