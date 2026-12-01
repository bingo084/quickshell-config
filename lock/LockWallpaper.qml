import QtQuick

Item {
    id: root
    required property url wallpaperSource
    required property rect clockArea
    required property rect authArea
    required property real completion
    property real clockShade
    property real authShade
    onClockAreaChanged: shadeSampler.requestPaint()
    onAuthAreaChanged: shadeSampler.requestPaint()

    component WallpaperShade: Canvas {
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onAvailableChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);
            ctx.save();
            ctx.scale(width, height);
            const gradient = ctx.createRadialGradient(0.5, 0.5, 0, 0.5, 0.5, 0.5);
            gradient.addColorStop(0, "rgba(0, 0, 0, 1)");
            gradient.addColorStop(0.4, "rgba(0, 0, 0, 0.7)");
            gradient.addColorStop(0.75, "rgba(0, 0, 0, 0.22)");
            gradient.addColorStop(1, "rgba(0, 0, 0, 0)");
            ctx.fillStyle = gradient;
            ctx.fillRect(0, 0, 1, 1);
            ctx.restore();
        }
    }

    Image {
        id: wallpaper
        anchors.fill: parent
        source: root.wallpaperSource
        fillMode: Image.PreserveAspectCrop
        sourceSize: Qt.size(Math.ceil(width * Screen.devicePixelRatio), Math.ceil(height * Screen.devicePixelRatio))
        asynchronous: true
    }
    Canvas {
        id: shadeSampler
        width: 120
        height: 72
        opacity: 0
        readonly property url sampleSource: root.wallpaperSource
        onAvailableChanged: {
            if (available)
                loadImage(sampleSource, Qt.size(320, 0));
        }
        onSampleSourceChanged: {
            if (available)
                loadImage(sampleSource, Qt.size(320, 0));
        }
        onImageLoaded: requestPaint()
        Connections {
            target: wallpaper
            function onStatusChanged() { shadeSampler.requestPaint(); }
            function onPaintedWidthChanged() { shadeSampler.requestPaint(); }
            function onPaintedHeightChanged() { shadeSampler.requestPaint(); }
        }

        function shadeFor(pixels, area, threshold, limit): real {
            const left = Math.max(0, Math.floor(area.x * width / root.width));
            const right = Math.min(width, Math.ceil((area.x + area.width) * width / root.width));
            const top = Math.max(0, Math.floor(area.y * height / root.height));
            const bottom = Math.min(height, Math.ceil((area.y + area.height) * height / root.height));
            const lightness = [];
            for (let y = top; y < bottom; y++) {
                for (let x = left; x < right; x++) {
                    const i = 4 * (y * width + x);
                    lightness.push((0.2126 * pixels[i] + 0.7152 * pixels[i + 1] + 0.0722 * pixels[i + 2]) / 255);
                }
            }
            lightness.sort((a, b) => a - b);
            const bright = lightness[Math.floor(0.9 * lightness.length)] ?? 0;
            return Math.min(limit, Math.max(0, (bright - threshold) * 0.58));
        }

        onPaint: {
            if (!isImageLoaded(sampleSource) || wallpaper.status !== Image.Ready || root.width === 0 || root.height === 0)
                return;
            const ctx = getContext("2d");
            const paintedWidth = wallpaper.paintedWidth * width / root.width;
            const paintedHeight = wallpaper.paintedHeight * height / root.height;
            ctx.clearRect(0, 0, width, height);
            ctx.drawImage(sampleSource, (width - paintedWidth) / 2, (height - paintedHeight) / 2, paintedWidth, paintedHeight);
            const pixels = ctx.getImageData(0, 0, width, height).data;
            root.clockShade = shadeFor(pixels, root.clockArea, 0.52, 0.09);
            root.authShade = shadeFor(pixels, root.authArea, 0.43, 0.12);
        }
    }
    WallpaperShade {
        x: root.clockArea.x + (root.clockArea.width - width) / 2
        y: root.clockArea.y + (root.clockArea.height - height) / 2
        width: Math.min(root.width, root.clockArea.width + 240)
        height: root.clockArea.height + 110
        visible: root.clockShade > 0
        opacity: (1 - root.completion) * root.clockShade
    }
    WallpaperShade {
        x: root.authArea.x + (root.authArea.width - width) / 2
        y: root.authArea.y + (root.authArea.height - height) / 2
        width: Math.min(root.width, root.authArea.width + 180)
        height: root.authArea.height + 88
        visible: root.authShade > 0
        opacity: root.authShade
    }
}
