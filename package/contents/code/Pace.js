// Gitpulse — how often to look, as one choice instead of five.
//
// The five intervals still exist, because the sources differ in cost by orders
// of magnitude. Almost nobody wants to think about that, so the settings offer
// a speed and only show the numbers to those who ask for them.
.pragma library

/** In the order they are offered. Seconds. "normal" is what main.xml ships. */
var SPEEDS = [
    {
        id: "relaxed",
        inbox: 180,
        search: 600,
        actions: 900
    },
    {
        id: "normal",
        inbox: 60,
        search: 180,
        actions: 300
    },
    {
        id: "fast",
        inbox: 30,
        search: 90,
        actions: 120
    }
];

/** Which speed these intervals are, or "custom" for none of them. */
function of(inbox, search, actions) {
    for (var i = 0; i < SPEEDS.length; i++) {
        var s = SPEEDS[i];
        if (s.inbox === inbox && s.search === search && s.actions === actions)
            return s.id;
    }
    return "custom";
}

function get(id) {
    return SPEEDS.filter(function (s) {
        return s.id === id;
    })[0] || null;
}
