import QtQuick
import Quickshell
import Quickshell.Io
import qs.components
import "Metrics.mjs" as Metrics

Scope {
    id: gpuState
    property string pciId
    property string model
    property var sample: null
    readonly property real usage: (sample?.usage ?? 0) / 100
    readonly property bool valid: sample !== null && sample.usage !== null
    readonly property int level: valid ? Metrics.level(usage, 0.5, 0.8) : 0
    readonly property real temperature: sample?.temperature ?? 0
    readonly property bool temperatureValid: sample !== null && sample.temperature !== null
    readonly property int temperatureLevel: temperatureValid ? Metrics.level(temperature, 70, 90) : 0
    property var history: []
    readonly property var stats: Metrics.usageStats(history)

    function parse(text: string) {
        const output = text.trim();
        if (output === "") {
            sample = null;
            return;
        }
        const fields = output.split(",").map(field => field.trim());
        if (fields.length !== 6) {
            sample = null;
            console.warn("Unexpected GPU query output:", output);
            return;
        }
        const values = fields.slice(1).map(field => {
            const value = Number(field || NaN);
            return Number.isFinite(value) && value >= 0 ? value : null;
        });
        const [usage, temperature, used, total, clock] = values;
        model = fields[0] || model;
        sample = {
            usage: usage !== null && usage <= 100 ? usage : null,
            temperature,
            memoryUsed: used !== null ? used * 1024 ** 2 : null,
            memoryTotal: total !== null && total > 0 ? total * 1024 ** 2 : null,
            clock
        };
    }

    function record() {
        history = Metrics.record(history, {
            value: valid ? usage * 100 : null
        });
    }

    function refresh() {
        if (pciId)
            runtimeStatus.reload();
        else
            record();
    }

    function resume() {
        gpuQuery.targetId = "";
        pciId = "";
        sample = null;
        history = [];
        gpuDiscovery.run();
    }

    function forgetDevice() {
        gpuQuery.targetId = "";
        pciId = "";
        model = "";
        sample = null;
    }

    Timer {
        interval: 30000
        running: gpuState.pciId === ""
        repeat: true
        onTriggered: gpuDiscovery.run()
    }

    Process {
        id: gpuDiscovery
        skipIfRunning: true
        running: true
        command: ["sh", "-c", `
            command -v nvidia-smi >/dev/null 2>&1 || exit 0
            for device in /sys/bus/pci/devices/*; do
                read -r vendor < "$device/vendor" || continue
                [ "$vendor" = 0x10de ] || continue
                read -r class < "$device/class" || continue
                case "$class" in 0x03*) ;; *) continue ;; esac
                [ -r "$device/power/runtime_status" ] || continue
                printf "%s\\n" "\${device##*/}"
                break
            done
        `]
        stdout: StdioCollector {
            id: discoveryOutput
        }
        onExited: exitCode => {
            gpuState.pciId = exitCode === 0 ? discoveryOutput.text.trim() : "";
            if (!gpuState.pciId)
                gpuState.model = "";
        }
    }

    FileView {
        id: runtimeStatus
        path: gpuState.pciId ? "/sys/bus/pci/devices/" + gpuState.pciId + "/power/runtime_status" : ""
        printErrors: false
        onLoaded: {
            if (!gpuState.pciId || gpuQuery.running)
                return;
            if (text().trim() === "active") {
                gpuQuery.targetId = gpuState.pciId;
                gpuQuery.run();
            } else {
                gpuState.sample = null;
                gpuState.record();
            }
        }
        onLoadFailed: gpuState.forgetDevice()
    }

    Process {
        id: gpuQuery
        property string targetId
        command: ["nvidia-smi", "-i", targetId, "--query-gpu=name,utilization.gpu,temperature.gpu,memory.used,memory.total,clocks.current.graphics", "--format=csv,noheader,nounits"]
        stdout: StdioCollector {
            id: gpuOutput
        }
        stderr: StdioCollector {
            id: gpuErrors
        }
        onExited: exitCode => {
            if (!targetId || targetId !== gpuState.pciId)
                return;
            targetId = "";
            if (exitCode === 0)
                gpuState.parse(gpuOutput.text);
            else {
                gpuState.sample = null;
                console.warn("GPU query failed (exit " + exitCode + "):", gpuErrors.text.trim());
            }
            gpuState.record();
        }
        // FailedToStart changes running without emitting exited.
        onRunningChanged: {
            if (!running && targetId)
                gpuState.forgetDevice();
        }
    }
}
