import QtQuick
import QtTest
import Quickshell.Io
import qs.Testing

// The real SystemStats (Core/Services) on Quickshell.Io stand-ins: the live figures' daemon runs only
// while a view holds it (acquire / release, counted), and a first sample says so (`sampled`).
Item {
    TestCase {
        name: "SystemStats"
        when: windowShown

        function daemons() {
            // (A Process started again is listed again: once here.)
            return IoLog.started.filter((p, i, all) => all.indexOf(p) === i && p.running && !p.killed && String(p.command).indexOf("get_processes.py") !== -1);
        }

        function test_counted_by_its_views() {
            compare(daemons().length, 0, "nothing at rest");
            SystemStats.acquire();
            compare(daemons().length, 1, "the first view starts it");
            SystemStats.acquire();
            compare(daemons().length, 1, "a second view starts nothing more");
            SystemStats.release();
            compare(daemons().length, 1, "still one view");
            const p = daemons()[0];
            SystemStats.release();
            verify(p.killed, "the last view stops it");
            p.land();
            compare(daemons().length, 0);
            SystemStats.release();      // one too many: no harm
            SystemStats.acquire();
            compare(daemons().length, 1, "counted from zero again");
            verify(!SystemStats.sampled);
            daemons()[0].stdout.read(JSON.stringify({ system: { cpu_usage: 12, mem_usage: 40, mem_used_gb: 3 } }));
            verify(SystemStats.sampled, "a sample came");
            compare(SystemStats.cpuUsage, 12);
            const q = daemons()[0];
            SystemStats.release();
            q.land();
            compare(SystemStats.cpuUsage, 12, "the last figures stay");
        }
    }
}
