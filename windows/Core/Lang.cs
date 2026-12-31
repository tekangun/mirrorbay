using System.Globalization;

namespace MirrorBay;

/// English or Turkish, following the Windows display language (override: MIRRORBAY_LANG=en|tr).
static class Lang
{
    public static readonly bool Turkish =
        (Environment.GetEnvironmentVariable("MIRRORBAY_LANG") is { Length: > 0 } l
            ? l : CultureInfo.CurrentUICulture.TwoLetterISOLanguageName) == "tr";

    public static string L(string en, string tr) => Turkish ? tr : en;
}
