import QtQuick
import QtQuick.Shapes
import qs.services

// Logo do WillOS: o "W" atravessado por um anel orbital.
// Com `animated`, um cometa percorre o anel (passando por trás do W na metade
// de cima) e um brilho no tom de destaque do tema acompanha o cometa.
Item {
    id: root

    readonly property real designWidth: 128
    readonly property real designHeight: 96

    property color ringColour: Theme.primary
    property color wingColour: Theme.fg
    property color accentColour: Theme.tertiary
    property color cometColour: Qt.lighter(accentColour, 1.25)

    property bool animated: false
    property int period: 7000 // ms por volta

    // Ângulo paramétrico do cometa na elipse do anel.
    property real t: 0

    // Elipse que passa pelo meio da faixa do anel (ajustada ao desenho).
    readonly property real cx: 64
    readonly property real cy: 48
    readonly property real ra: 55
    readonly property real rb: 18.5
    readonly property real tilt: -15 * Math.PI / 180

    function px(t: real): real {
        return cx + ra * Math.cos(t) * Math.cos(tilt) - rb * Math.sin(t) * Math.sin(tilt);
    }

    function py(t: real): real {
        return cy + ra * Math.cos(t) * Math.sin(tilt) + rb * Math.sin(t) * Math.cos(tilt);
    }

    implicitWidth: designWidth
    implicitHeight: designHeight

    // Multiplicador de velocidade (ex.: acelerar no hover), suavizado.
    property real speed: 1

    Behavior on speed {
        NumberAnimation { duration: 900; easing.type: Easing.OutCubic }
    }

    FrameAnimation {
        running: root.animated && root.visible
        onTriggered: root.t = (root.t + frameTime * root.speed * Math.PI * 2000 / root.period) % (Math.PI * 2)
    }

    // Brilho do arco: segue o cometa (o ConicalGradient conta o ângulo no
    // sentido anti-horário, por isso o sinal invertido).
    ConicalGradient {
        id: sweep

        centerX: root.cx
        centerY: root.cy
        angle: -Math.atan2(root.py(root.t) - root.cy, root.px(root.t) - root.cx) * 180 / Math.PI

        GradientStop { position: 0; color: root.cometColour }
        GradientStop { position: 0.16; color: root.ringColour }
        GradientStop { position: 0.84; color: root.ringColour }
        GradientStop { position: 1; color: root.cometColour }
    }

    Item {
        anchors.centerIn: parent
        width: root.designWidth
        height: root.designHeight
        scale: Math.min(root.width / width, root.height / height)
        transformOrigin: Item.Center

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                fillColor: root.ringColour
                strokeColor: "transparent"
                fillGradient: root.animated ? sweep : null

                PathSvg {
                    path: "M 106.15 24.22 L 107.78 24.61 L 109.33 25.05 L 110.78 25.55 L 112.14 26.11 L 113.41 26.73 L 114.57 27.41 L 115.63 28.17 L 116.58 28.99 L 117.42 29.90 L 118.12 30.87 L 118.69 31.92 L 119.10 33.04 L 119.35 34.19 L 119.44 35.38 L 119.37 36.58 L 119.14 37.78 L 118.78 38.98 L 118.28 40.16 L 117.65 41.34 L 116.91 42.51 L 116.04 43.67 L 115.07 44.83 L 113.99 45.99 L 112.80 47.14 L 111.50 48.29 L 110.10 49.44 L 108.61 50.58 L 107.02 51.71 L 105.33 52.83 L 103.55 53.94 L 101.69 55.04 L 99.75 56.13 L 97.73 57.19 L 95.63 58.24 L 93.47 59.27 L 91.24 60.28 L 88.95 61.26 L 86.61 62.21 L 84.22 63.13 L 81.78 64.02 L 79.31 64.88 L 76.80 65.71 L 74.26 66.49 L 71.70 67.24 L 69.13 67.95 L 66.54 68.62 L 63.95 69.24 L 61.36 69.82 L 58.78 70.36 L 56.21 70.84 L 53.66 71.28 L 51.13 71.67 L 48.63 72.01 L 46.16 72.29 L 43.74 72.53 L 41.36 72.71 L 39.03 72.84 L 36.75 72.92 L 34.53 72.95 L 32.38 72.92 L 30.30 72.83 L 28.29 72.70 L 26.36 72.50 L 24.51 72.26 L 22.74 71.95 L 21.06 71.60 L 19.46 71.19 L 17.96 70.72 L 16.55 70.19 L 15.24 69.60 L 14.02 68.95 L 12.91 68.23 L 11.90 67.44 L 11.00 66.58 L 10.23 65.64 L 9.59 64.63 L 9.09 63.55 L 8.76 62.41 L 8.58 61.24 L 8.57 60.04 L 8.72 58.84 L 9.02 57.64 L 9.45 56.45 L 10.01 55.27 L 10.69 54.10 L 11.50 52.93 L 12.41 51.77 L 13.44 50.61 L 14.57 49.45 L 15.81 48.30 L 17.16 47.15 L 18.60 46.01 L 20.15 44.88 L 21.79 43.75 L 23.51 42.63 L 25.33 41.52 L 27.47 45.14 L 25.75 46.19 L 24.11 47.24 L 22.58 48.30 L 21.15 49.35 L 19.82 50.40 L 18.60 51.44 L 17.50 52.47 L 16.51 53.48 L 15.63 54.46 L 14.88 55.42 L 14.24 56.35 L 13.72 57.24 L 13.32 58.08 L 13.03 58.87 L 12.85 59.61 L 12.77 60.29 L 12.77 60.92 L 12.86 61.51 L 13.03 62.07 L 13.28 62.63 L 13.62 63.17 L 14.08 63.72 L 14.65 64.27 L 15.33 64.80 L 16.15 65.33 L 17.08 65.83 L 18.14 66.30 L 19.32 66.74 L 20.61 67.15 L 22.01 67.51 L 23.52 67.83 L 25.14 68.10 L 26.84 68.33 L 28.64 68.51 L 30.53 68.64 L 32.50 68.72 L 34.54 68.75 L 36.65 68.72 L 38.84 68.65 L 41.08 68.52 L 43.37 68.35 L 45.72 68.12 L 48.10 67.84 L 50.53 67.51 L 52.98 67.13 L 55.46 66.71 L 57.97 66.24 L 60.48 65.72 L 63.00 65.15 L 65.53 64.54 L 68.05 63.89 L 70.56 63.20 L 73.05 62.47 L 75.52 61.71 L 77.96 60.90 L 80.37 60.07 L 82.74 59.20 L 85.06 58.30 L 87.34 57.38 L 89.55 56.43 L 91.71 55.46 L 93.79 54.47 L 95.81 53.46 L 97.75 52.44 L 99.60 51.40 L 101.37 50.36 L 103.05 49.30 L 104.64 48.25 L 106.12 47.19 L 107.50 46.14 L 108.78 45.10 L 109.94 44.06 L 110.99 43.04 L 111.93 42.05 L 112.75 41.07 L 113.45 40.13 L 114.03 39.22 L 114.49 38.35 L 114.83 37.53 L 115.07 36.77 L 115.20 36.06 L 115.24 35.40 L 115.20 34.79 L 115.07 34.22 L 114.86 33.66 L 114.57 33.11 L 114.17 32.56 L 113.66 32.02 L 113.04 31.47 L 112.29 30.94 L 111.42 30.43 L 110.42 29.94 L 109.31 29.48 L 108.07 29.06 L 106.73 28.67 L 105.27 28.33 Z"
                }
            }
            ShapePath {
                fillColor: root.ringColour
                strokeColor: "transparent"
                fillGradient: root.animated ? sweep : null

                PathSvg {
                    path: "M 44.87 32.46 L 45.53 32.22 L 46.20 31.98 L 46.87 31.75 L 47.54 31.51 L 48.21 31.28 L 48.88 31.05 L 49.56 30.83 L 50.24 30.60 L 50.92 30.38 L 51.61 30.16 L 52.87 34.17 L 52.21 34.38 L 51.54 34.60 L 50.88 34.81 L 50.22 35.03 L 49.56 35.26 L 48.91 35.48 L 48.26 35.71 L 47.61 35.94 L 46.96 36.17 L 46.32 36.41 Z"
                }
            }
            ShapePath {
                fillColor: root.ringColour
                strokeColor: "transparent"
                fillGradient: root.animated ? sweep : null

                PathSvg {
                    path: "M 74.14 24.75 L 75.15 24.59 L 76.16 24.44 L 77.17 24.29 L 78.17 24.15 L 79.17 24.02 L 80.16 23.90 L 81.15 23.78 L 82.12 23.68 L 83.10 23.58 L 84.06 23.49 L 85.02 23.41 L 85.97 23.33 L 86.28 27.52 L 85.36 27.59 L 84.44 27.67 L 83.50 27.76 L 82.56 27.85 L 81.62 27.96 L 80.66 28.07 L 79.70 28.19 L 78.73 28.31 L 77.76 28.45 L 76.79 28.59 L 75.80 28.74 L 74.82 28.90 Z"
                }
            }
        }

        // Cometa + rastro. Na metade de cima do anel fica atrás do W (z 0),
        // na de baixo, à frente (z 2).
        Repeater {
            model: root.animated ? 12 : 0

            delegate: Rectangle {
                required property int index

                readonly property real pt: root.t - index * 0.075
                readonly property real front: Math.sin(pt)
                readonly property real size: (index === 0 ? 6.4 : 5 - index * 0.32)

                x: root.px(pt) - width / 2
                y: root.py(pt) - height / 2
                z: front > 0 ? 2 : 0
                width: size
                height: size
                radius: size / 2
                color: index === 0 ? root.cometColour : Qt.tint(root.ringColour, Theme.alpha(root.cometColour, 1 - index / 12))
                opacity: (1 - index / 13) * (0.3 + 0.7 * Math.min(1, Math.max(0, (front + 0.35) / 0.7)))
            }
        }

        Shape {
            anchors.fill: parent
            z: 1
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                fillColor: root.wingColour
                strokeColor: "transparent"

                PathSvg {
                    path: "M 27.40 21.00 Q 25.00 21.00 25.76 23.28 L 40.13 66.38 Q 40.13 66.38 40.13 66.38 L 39.73 66.40 Q 39.73 66.40 39.73 66.40 L 40.95 66.33 Q 40.95 66.33 40.95 66.33 L 42.19 66.24 Q 42.19 66.24 42.19 66.24 L 43.45 66.13 Q 43.45 66.13 43.45 66.13 L 44.72 66.01 Q 44.72 66.01 44.72 66.01 L 46.01 65.87 Q 46.01 65.87 46.01 65.87 L 47.31 65.72 Q 47.31 65.72 47.31 65.72 L 48.62 65.55 Q 48.62 65.55 48.62 65.55 L 49.94 65.37 Q 49.94 65.37 49.94 65.37 L 51.27 65.18 Q 51.27 65.18 51.27 65.18 L 52.62 64.96 Q 52.62 64.96 52.62 64.96 L 52.59 64.97 Q 52.59 64.97 52.59 64.97 L 64.00 43.00 Q 64.00 43.00 64.00 43.00 L 72.94 60.21 Q 72.94 60.21 72.94 60.21 L 71.80 60.55 Q 71.80 60.55 71.80 60.55 L 73.16 60.14 Q 73.16 60.14 73.16 60.14 L 74.51 59.72 Q 74.51 59.72 74.51 59.72 L 75.85 59.29 Q 75.85 59.29 75.85 59.29 L 77.18 58.85 Q 77.18 58.85 77.18 58.85 L 78.50 58.40 Q 78.50 58.40 78.50 58.40 L 79.81 57.93 Q 79.81 57.93 79.81 57.93 L 81.10 57.46 Q 81.10 57.46 81.10 57.46 L 82.39 56.98 Q 82.39 56.98 82.39 56.98 L 83.65 56.49 Q 83.65 56.49 83.65 56.49 L 84.91 56.00 Q 84.91 56.00 84.91 56.00 L 86.14 55.49 Q 86.14 55.49 86.14 55.49 L 87.36 54.98 Q 87.36 54.98 87.36 54.98 L 88.56 54.46 Q 88.56 54.46 88.56 54.46 L 89.75 53.94 Q 89.75 53.94 89.75 53.94 L 90.91 53.41 Q 90.91 53.41 90.91 53.41 L 92.05 52.87 Q 92.05 52.87 92.05 52.87 L 93.17 52.33 Q 93.17 52.33 93.17 52.33 L 92.77 52.52 Q 92.44 52.68 92.56 52.33 L 102.24 23.28 Q 103.00 21.00 100.60 21.00 L 94.40 21.00 Q 92.00 21.00 91.29 23.29 L 82.71 51.21 Q 82.00 53.50 80.96 51.34 L 70.04 28.66 Q 69.00 26.50 66.60 26.50 L 61.40 26.50 Q 59.00 26.50 57.96 28.66 L 47.04 51.34 Q 46.00 53.50 45.29 51.21 L 36.71 23.29 Q 36.00 21.00 33.60 21.00 Z"
                }
            }
            ShapePath {
                fillColor: root.wingColour
                strokeColor: "transparent"

                PathSvg {
                    path: "M 76.96 67.96 Q 76.96 67.96 76.96 67.96 L 77.26 68.53 Q 77.50 69.00 78.03 69.00 L 84.80 69.00 Q 87.00 69.00 87.70 66.91 L 88.76 63.71 Q 88.76 63.71 88.76 63.71 L 88.12 63.98 Q 88.12 63.98 88.12 63.98 L 86.78 64.50 Q 86.78 64.50 86.78 64.50 L 85.44 65.02 Q 85.44 65.02 85.44 65.02 L 84.08 65.53 Q 84.08 65.53 84.08 65.53 L 82.71 66.03 Q 82.71 66.03 82.71 66.03 L 81.32 66.52 Q 81.32 66.52 81.32 66.52 L 79.93 67.00 Q 79.93 67.00 79.93 67.00 L 78.52 67.46 Q 78.52 67.46 78.52 67.46 L 77.11 67.92 Q 77.11 67.92 77.11 67.92 Z"
                }
            }
        }
    }
}
