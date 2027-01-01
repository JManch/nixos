pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

// Controls a room in Home Assistant. Only connected whilst the page is open. State changes
// get pushed to us so there is no polling.
Singleton {
    id: root

    readonly property var config: Config.homeAssistant
    readonly property string room: config.room

    readonly property string lights: `light.${room}_lights`
    readonly property string blinds: `cover.${room}_blinds`
    readonly property string autoLights: `input_boolean.${room}_automated_lights_toggle`
    readonly property string autoBlinds: `input_boolean.${room}_automated_blinds_close`
    readonly property string adaptive: `switch.adaptive_lighting_${room}_adaptive_lighting`
    readonly property string sleepMode: `switch.adaptive_lighting_sleep_mode_${room}_adaptive_lighting`
    readonly property string airConditioning: config.airConditioning ? `climate.${config.airConditioning}` : ""
    readonly property string underfloorHeating: config.underfloorHeating ? `climate.${config.underfloorHeating}` : ""
    readonly property string temperature: config.temperature ? `sensor.${config.temperature}` : ""

    // Number of pages. There can briefly be two when moving to another monitor.
    property int users: 0
    readonly property bool open: users > 0
    // Whether we have the state of everything
    property bool ready: false
    property bool failed: false
    // Repeated attempts with the wrong token could get us banned, so don't retry
    property bool rejected: false

    // Last reported state of each entity
    property var entities: ({})
    // Requested values that haven't been reported yet, by entity and attribute. Displayed
    // in the meantime so that the controls respond immediately.
    property var requested: ({})

    // Stays selected whilst the page is closed
    property int tab: 0

    property int lastId: 0
    property int subscription: 0

    function exists(id: string): bool {
        return id in entities;
    }

    function available(id: string): bool {
        return ready && exists(id) && entities[id].state !== "unavailable";
    }

    // Value of an attribute, or the state itself
    function get(id: string, name: string): var {
        return requested[id]?.[name]?.value ?? reported(id, name);
    }

    function reported(id: string, name: string): var {
        const entity = entities[id];
        return name === "state" ? entity?.state : entity?.attributes[name];
    }

    function isOn(id: string): bool {
        return get(id, "state") === "on";
    }

    function send(message: var): int {
        lastId += 1;
        socket.item.sendTextMessage(JSON.stringify(Object.assign({ id: lastId }, message)));
        return lastId;
    }

    // Changes are the values that we expect it to result in
    function call(action: string, id: string, data: var, changes: var): void {
        if (!ready)
            return;
        const [domain, service] = action.split(".");
        request(id, changes, send({ type: "call_service", domain, service, service_data: Object.assign({ entity_id: id }, data) }));
    }

    // Display values before they are reported, or even sent if there is no call yet
    function request(id: string, changes: var, callId: int): void {
        const expires = Date.now() + 3000;
        const values = Object.assign({}, requested[id]);
        for (const name in changes)
            values[name] = { value: changes[name], expires, callId };
        requested = Object.assign({}, requested, { [id]: values });
        expiry.restart();
    }

    // Drop requested values, which goes back to displaying the reported ones
    function settle(done: var): void {
        const next = {};
        for (const id in requested) {
            for (const name in requested[id]) {
                if (!done(id, name, requested[id][name]))
                    next[id] = Object.assign({}, next[id], { [name]: requested[id][name] });
            }
        }
        requested = next;
    }

    function matches(id: string, name: string, value: var): bool {
        const current = reported(id, name);
        // Lights round to what they support
        return typeof value === "number" && typeof current === "number" ? Math.abs(current - value) <= Math.max(1, value * 0.01) && (Number.isInteger(value) || current === value) : current === value;
    }

    function toggle(id: string): void {
        const on = !isOn(id);
        call(on ? "homeassistant.turn_on" : "homeassistant.turn_off", id, {}, { state: on ? "on" : "off" });
    }

    // From "fan_only" to "Fan only"
    function describe(state: string): string {
        return (state.charAt(0).toUpperCase() + state.slice(1)).replace(/_/g, " ");
    }

    // Lights

    readonly property bool lightsOn: isOn(lights)
    readonly property real brightness: lightsOn ? (get(lights, "brightness") ?? 0) / 255 : 0
    readonly property real minKelvin: get(lights, "min_color_temp_kelvin") ?? 2000
    readonly property real maxKelvin: get(lights, "max_color_temp_kelvin") ?? 6500
    // 0 if the lights are off or have a color
    readonly property int kelvin: lightsOn ? get(lights, "color_temp_kelvin") ?? 0 : 0
    // Adaptive lighting lists the lights that it leaves alone because they were changed
    readonly property bool adaptivePaused: isOn(adaptive) && (get(adaptive, "manual_control")?.length ?? 0) > 0

    function setBrightness(value: real): void {
        // Zero would turn them off
        changeLights("brightness", Math.max(3, Math.round(value * 255)));
    }

    function setKelvin(value: real): void {
        changeLights("color_temp_kelvin", Math.round(value / 50) * 50);
    }

    function changeLights(name: string, value: int): void {
        if (!available(lights))
            return;
        request(lights, { state: "on", [name]: value }, 0);
        lightChanges.queue(name, value);
    }

    // Without this it would soon change them back. It can't detect changes by itself
    // because it controls the lights individually and we control the group.
    function pauseAdaptive(): void {
        if (isOn(adaptive) && !adaptivePaused)
            call("adaptive_lighting.set_manual_control", adaptive, { manual_control: true }, { manual_control: [lights] });
    }

    function toggleAdaptive(): void {
        if (adaptivePaused)
            call("adaptive_lighting.set_manual_control", adaptive, { manual_control: false }, { manual_control: [] });
        else
            toggle(adaptive);
    }

    // Blinds

    // Positions that were asked for, until they get there
    property var blindTargets: ({})

    function blindPosition(id: string): int {
        return get(id, "current_position") ?? (get(id, "state") === "closed" ? 0 : 100);
    }

    // -1 if it isn't going anywhere
    function blindTarget(id: string): int {
        return blindTargets[id]?.position ?? -1;
    }

    function moveBlind(id: string, position: int): void {
        if (!available(id) || position === blindPosition(id))
            return;
        // Whichever was asked for last is what they are doing
        const others = id === blinds ? {} : Object.assign({}, blindTargets, { [blinds]: undefined });
        blindTargets = Object.assign({}, others, { [id]: { position, started: Date.now() } });
        blindsStart.restart();
        call("cover.set_cover_position", id, { position }, {});
    }

    // Forget the targets of blinds that got there or stopped. They take a moment to start
    // moving, or never do if they are already there.
    function settleBlinds(): void {
        const moving = Object.entries(blindTargets).filter(([id, target]) => target && Math.abs(blindPosition(id) - target.position) > 1 && (["opening", "closing"].includes(get(id, "state")) || Date.now() - target.started < 3000));
        if (moving.length < Object.keys(blindTargets).length)
            blindTargets = moving.reduce((targets, [id, target]) => Object.assign(targets, { [id]: target }), {});
    }

    // Climate

    function setMode(id: string, mode: string): void {
        call("climate.set_hvac_mode", id, { hvac_mode: mode }, { state: mode });
    }

    function stepTemperature(id: string, steps: int): void {
        const current = get(id, "temperature");
        if (!available(id) || typeof current !== "number")
            return;
        const step = get(id, "target_temp_step") ?? 0.5;
        const value = Math.max(get(id, "min_temp") ?? 5, Math.min(get(id, "max_temp") ?? 35, current + steps * step));
        request(id, { temperature: value }, 0);
        temperatureChanges.queue(id, value);
    }

    function update(changes: var): void {
        const next = Object.assign({}, entities);
        for (const id in changes.a ?? {})
            next[id] = { state: changes.a[id].s, attributes: changes.a[id].a ?? {} };
        for (const id in changes.c ?? {}) {
            const { "+": added, "-": removed } = changes.c[id];
            const attributes = Object.assign({}, next[id]?.attributes, added?.a);
            for (const name of removed?.a ?? [])
                delete attributes[name];
            next[id] = { state: added?.s ?? next[id]?.state, attributes };
        }
        for (const id of changes.r ?? [])
            delete next[id];
        entities = next;
        settle((id, name, request) => matches(id, name, request.value));
        settleBlinds();
    }

    function receive(message: var): void {
        switch (message.type) {
        case "auth_required":
            socket.item.sendTextMessage(JSON.stringify({ type: "auth", access_token: token.text().trim() }));
            break;
        case "auth_ok":
            subscription = send({
                type: "subscribe_entities",
                entity_ids: [lights, blinds, autoLights, autoBlinds, adaptive, sleepMode, airConditioning, underfloorHeating, temperature, ...[].concat(...config.spotlights).map(id => `light.${id}`), ...config.lights.map(light => `light.${light.id}`), ...config.blinds.map(blind => `cover.${blind.id}`)].filter(id => id !== "")
            });
            break;
        case "auth_invalid":
            console.warn("Home Assistant rejected the token");
            failed = true;
            // Closes the socket that is calling us
            Qt.callLater(() => rejected = true);
            break;
        case "event":
            if (message.id !== subscription)
                break;
            update(message.event);
            ready = true;
            failed = false;
            break;
        case "result":
            if (!message.success) {
                console.warn(`Home Assistant request failed: ${message.error?.message}`);
                settle((id, name, request) => request.callId === message.id);
            }
            break;
        }
    }

    function fail(): void {
        if (!open)
            return;
        failed = true;
        retry.restart();
    }

    function reset(): void {
        ready = false;
        entities = {};
        requested = {};
        blindTargets = {};
        lastId = 0;
    }

    // Changes that are collected before sending them
    component Changes: Timer {
        property var pending: ({})

        // Sends the pending changes
        signal flush(changes: var)

        function queue(name: string, value: var): void {
            pending[name] = value;
            if (!running)
                start();
        }

        onTriggered: {
            const changes = pending;
            pending = {};
            flush(changes);
        }
    }

    // Limits how often changes are sent whilst dragging
    Changes {
        id: lightChanges

        interval: 200
        onFlush: changes => {
            root.pauseAdaptive();
            root.call("light.turn_on", root.lights, changes, Object.assign({ state: "on" }, changes));
        }
    }

    // Waits for the last press
    Changes {
        id: temperatureChanges

        function queue(name: string, value: var): void {
            pending[name] = value;
            restart();
        }

        interval: 500
        onFlush: changes => {
            for (const id in changes)
                root.call("climate.set_temperature", id, { temperature: changes[id] }, { temperature: changes[id] });
        }
    }

    Timer {
        id: blindsStart

        interval: 3050
        onTriggered: root.settleBlinds()
    }

    // Stay connected for long enough to send the last changes
    Timer {
        id: linger

        interval: 1000
    }

    onOpenChanged: {
        if (open) {
            failed = false;
            rejected = false;
            linger.stop();
            token.reload();
        } else {
            linger.restart();
        }
    }

    FileView {
        id: token

        path: root.config.tokenFile.replace(/\$\{(\w+)\}/g, (_, name) => Quickshell.env(name) ?? "")
        blockLoading: true
    }

    // Loaded by path because the web socket module is only installed on hosts that use it, and
    // all hosts load this file
    Loader {
        id: socket

        active: (root.open || linger.running) && !retry.running && !root.rejected
        source: "Socket.qml"
        onActiveChanged: {
            // Never show an old state the next time
            if (!active)
                root.reset();
        }
    }

    Timer {
        id: retry

        interval: 2000
        onTriggered: token.reload()
    }

    // Give up on changes that never got reported
    Timer {
        id: expiry

        interval: 3050
        onTriggered: {
            const now = Date.now();
            root.settle((id, name, request) => request.expires <= now);
            if (Object.keys(root.requested).length > 0)
                restart();
        }
    }
}
