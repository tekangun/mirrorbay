using System.Drawing.Drawing2D;

namespace MirrorBay;

enum Glyph { ScreenOn, ScreenOff, Lock, Camera, Record, Stop, Home, Back, Recents, Bell, VolumeUp, VolumeDown, RotateLeft, RotateRight, More }

/// Panel icons: Windows' own icon font, plus the ones it doesn't have.
static class Icons
{
    static readonly string Font = Installed("Segoe Fluent Icons") ? "Segoe Fluent Icons" : "Segoe MDL2 Assets";

    static bool Installed(string name)
    {
        using var f = new Font(name, 10);
        return f.Name == name;
    }

    static string Code(Glyph g) => g switch
    {
        Glyph.ScreenOn or Glyph.ScreenOff => "\uE8EA",
        Glyph.Lock => "\uE72E",
        Glyph.Camera => "\uE722",
        Glyph.Record => "\uE7C8",
        Glyph.Stop => "\uE71A",
        Glyph.Home => "\uE80F",
        Glyph.Back => "\uE72B",
        Glyph.Recents => "\uE7C4",
        Glyph.Bell => "\uEA8F",
        Glyph.VolumeUp => "\uE995",
        Glyph.VolumeDown => "\uE993",
        _ => "\uE712",
    };

    public static void Draw(Graphics g, Glyph glyph, Rectangle box, Color color, float size)
    {
        g.SmoothingMode = SmoothingMode.AntiAlias;
        g.TextRenderingHint = System.Drawing.Text.TextRenderingHint.AntiAliasGridFit;
        var cx = box.X + box.Width / 2f;
        var cy = box.Y + box.Height / 2f;
        using var brush = new SolidBrush(color);
        using var pen = new Pen(color, size / 11) { StartCap = LineCap.Round, EndCap = LineCap.Round };

        if (glyph is Glyph.RotateLeft or Glyph.RotateRight)
        {
            var state = g.Save();
            g.TranslateTransform(cx, cy);
            if (glyph == Glyph.RotateLeft) g.ScaleTransform(-1, 1);
            // A clockwise arc that ends at the upper right, with an arrow head
            float r = size * 0.42f, head = size * 0.24f;
            const float end = -40;
            g.DrawArc(pen, -r, -r, 2 * r, 2 * r, end - 285, 285);
            var a = end * MathF.PI / 180;
            var tip = new PointF(r * MathF.Cos(a), r * MathF.Sin(a));
            var along = new PointF(-MathF.Sin(a), MathF.Cos(a));
            var across = new PointF(MathF.Cos(a), MathF.Sin(a));
            g.FillPolygon(brush,
            [
                new PointF(tip.X + along.X * head, tip.Y + along.Y * head),
                new PointF(tip.X + across.X * head * 0.8f, tip.Y + across.Y * head * 0.8f),
                new PointF(tip.X - across.X * head * 0.8f, tip.Y - across.Y * head * 0.8f),
            ]);
            g.Restore(state);
            return;
        }

        using var font = new Font(Font, size, GraphicsUnit.Pixel);
        using var center = new StringFormat(StringFormat.GenericTypographic)
        { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center };
        g.DrawString(Code(glyph), font, brush, new PointF(cx, cy), center);
        if (glyph == Glyph.ScreenOff)
            g.DrawLine(pen, cx - size * 0.48f, cy - size * 0.48f, cx + size * 0.48f, cy + size * 0.48f);
    }
}
