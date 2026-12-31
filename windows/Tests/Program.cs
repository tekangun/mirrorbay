// Plain checks, no test framework. With --live it also lists the devices adb sees (read-only).
using System.Text;
using MirrorBay;

var failed = 0;
void Eq<T>(string what, T got, T want)
{
    if (EqualityComparer<T>.Default.Equals(got, want)) return;
    failed++;
    Console.WriteLine($"FAIL {what}: got [{got}], want [{want}]");
}
string Join(IEnumerable<string> s) => string.Join("|", s);

var tmp = Directory.CreateTempSubdirectory("mirrorbay-test").FullName;
var store = new Store(tmp);

Eq("devices", Join(Adb.ParseDevices("List of devices attached\nRF8\tdevice\r\nadb-X (2)._adb-tls-connect._tcp\tdevice\nQ\tunauthorized\n\n")
    .Select(d => d.Serial + "=" + d.State)), "RF8=device|adb-X (2)._adb-tls-connect._tcp=device|Q=unauthorized");
Eq("usb", Device.IsUsbSerial("RF8"), true);
Eq("ip", Device.IsUsbSerial("192.168.1.5:5555"), false);
Eq("tls", Device.IsUsbSerial("adb-X._adb-tls-connect._tcp"), false);

const string mdns = "List of discovered mdns services\nadb-A\t_adb-tls-connect._tcp\t192.168.1.5:40001\nadb-A\t_adb-tls-pairing._tcp\t192.168.1.5:40002\n";
Eq("mdns connect", Join(Adb.ParseMdns(mdns, "_adb-tls-connect")), "192.168.1.5:40001");
Eq("mdns pairing", Join(Adb.ParseMdns(mdns, "_adb-tls-pairing")), "192.168.1.5:40002");
Eq("address", Adb.IsAddress("192.168.1.5:40002"), true);
Eq("address without port", Adb.IsAddress("192.168.1.5"), false);
Eq("connected", Adb.Connected("already connected to 1.2.3.4:5555"), true);
Eq("not connected", Adb.Connected("failed to connect to 1.2.3.4:5555"), false);

Eq("owner tr", DeviceName.Friendly("Ayşe adlı kişiye ait A31", "samsung", "SM-A315F"), "Galaxy A31");
Eq("owner en", DeviceName.Friendly("John’s Pixel 9", "google", "Pixel 9"), "Pixel 9");
Eq("no name", DeviceName.Friendly("null", "xiaomi", "M2101"), "xiaomi M2101");
Eq("nothing", DeviceName.Friendly("", "", ""), "Android");
Eq("forbidden characters", DeviceName.Clean("a/b:c*?\"<>|d"), "abcd");

Eq("orientation", Commands.ParseOrientation("x\n Viewport INTERNAL: displayId=0, port=0, orientation=3, logicalFrame"), 3);
Eq("no orientation", Commands.ParseOrientation("Viewport EXTERNAL: orientation=1"), null);
var png = new byte[] { 0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 7 };
Eq("png after warning", Commands.PngIn([.. Encoding.ASCII.GetBytes("[Warning]\n"), .. png])?.Length, 9);
Eq("no png", Commands.PngIn(Encoding.ASCII.GetBytes("error")), null);

store.SaveFrame("a:b", new(-1200, 40, 400, 800));
Eq("frame", store.LoadFrame("a:b"), new Frame(-1200, 40, 400, 800));
Eq("no frame", store.LoadFrame("none"), null);
Eq("tiny frame", Frame.Parse("0 0 20 20"), null);
store.SetKeepScreenOn("X", true); store.SetKeepScreenOn("X", true); store.SetKeepScreenOn("Y", true); store.SetKeepScreenOn("X", false);
Eq("screen on", store.KeepScreenOn("Y"), true);
Eq("screen off", store.KeepScreenOn("X"), false);
File.WriteAllText(Path.Combine(tmp, "names"), "RF8=My Phone\n");
Eq("custom name", store.CustomName("RF8"), "My Phone");

var d = new Device("RF8", "RF8", "A31");
Eq("arguments", Join(Scrcpy.Arguments(d, true, new(1, 2, 300, 600))),
    "-s|RF8|--window-title=A31 — USB|--video-bit-rate=8M|--max-size=1920|--stay-awake|--window-x=1|--window-y=2|--window-width=300|--window-height=600|--turn-screen-off|--power-off-on-close");
Eq("arguments, screen on", Scrcpy.Arguments(d, false, null).Count, 6);

Eq("missing tool", (await Exec.Run("no-such-tool", [])).Code, -1);

if (args.Contains("--live"))
{
    var adb = new Adb("adb", store);
    var (devices, unauthorized) = await adb.List();
    foreach (var x in devices)
    {
        var o = Commands.ParseOrientation((await adb.Shell(x.Serial, "dumpsys input")).Text);
        Console.WriteLine($"{x.Label}, orientation {o?.ToString() ?? "?"}");
    }
    Console.WriteLine($"unauthorized: {unauthorized}");
}

Directory.Delete(tmp, true);
Console.WriteLine(failed == 0 ? "All checks passed" : $"{failed} failed");
return failed == 0 ? 0 : 1;
