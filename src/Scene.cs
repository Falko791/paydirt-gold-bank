// The wash-up: the mat is rinsed, the shaker table parts sand from gold, the jar fills, then the result.
// Only drawing in here: no files, no network. PowerShell compiles this text when the window opens (Add-Type).
using System;
using System.Collections.Generic;
using System.Globalization;
using System.Windows;
using System.Windows.Media;

public class GoldScene : FrameworkElement
{
    // What to show, set before Restart
    public double Oz, M3, Per100;                 // Per100 below 0: not known
    public string Money = "", TextOz = "", TextM3 = "", TextPer100 = "", TextMoney = "", TextNoM3 = "", Text1 = "", Text2 = "", Text3 = "", Hint = "";
    public CultureInfo Culture = CultureInfo.InvariantCulture;
    public event EventHandler Finished;           // the result stands

    public const double ResultAt = 9.6;
    const double Step = 1.0 / 60;
    double t; bool told; Random rnd;
    double due1, due2, due3; int goldOut, goldIn; int goldAll; double sandIn, blackIn;

    struct Grain { public int Kind, Stage; public double U, V, X, Y, VX, VY, S, Goal; public Brush B; }
    readonly List<Grain> grains = new List<Grain>();
    struct Spot { public double X, Y, S; public bool Gold; }
    readonly List<Spot> mat = new List<Spot>();
    readonly List<Point> flakes = new List<Point>();

    static Brush Br(string hex) { var b = (Brush)new BrushConverter().ConvertFromString(hex); b.Freeze(); return b; }
    static Pen P(Brush b, double w) { var p = new Pen(b, w); p.LineJoin = PenLineJoin.Round; p.StartLineCap = p.EndLineCap = PenLineCap.Round; p.Freeze(); return p; }
    static readonly Brush Bark = Br("#2B1A10"), Night = Br("#120A05"), Soil = Br("#4A3120"), Soil2 = Br("#8A6748"), Dust = Br("#B99A74"), Cream = Br("#F4E6CC"), Yellow = Br("#F5C31C"),
        Amber = Br("#E0A414"), Shine = Br("#FFE07A"), MatClean = Br("#4E8A45"), MatRib = Br("#3A6B34"), Mud = Br("#7A5534"), MudDark = Br("#5E3F26"),
        Deck = Br("#3F7FA8"), DeckEdge = Br("#2C5F84"), Riffle = Br("#2A587A"), Water = Br("#A9D6EA"), Film = Br("#30D8F0FF"), Steel = Br("#8C8F92"),
        Sand1 = Br("#C9A26B"), Sand2 = Br("#A97B4A"), Sand3 = Br("#DDBE8C"), Black = Br("#17110D"), Glass = Br("#24DDF3FA"), Glint = Br("#70FFFFFF");
    static readonly Pen Line4 = P(Night, 4), Line3 = P(Night, 3), RibPen = P(MatRib, 3), RifflePen = P(Riffle, 3), WaterPen = P(Water, 2), GlassPen = P(Cream, 4), LegPen = P(Night, 12), LegIn = P(Steel, 6), PipePen = P(Night, 14), PipeIn = P(Steel, 8);
    static readonly Typeface Face = new Typeface(new FontFamily("Bahnschrift, Segoe UI"), FontStyles.Normal, FontWeights.Bold, FontStretches.Normal);
    static readonly Typeface Light = new Typeface(new FontFamily("Bahnschrift, Segoe UI"), FontStyles.Normal, FontWeights.Normal, FontStretches.Normal);

    // The table's deck, seen from the front: back left, back right, front right, front left
    static readonly Point A = new Point(296, 350), B = new Point(690, 326), C = new Point(724, 464), D = new Point(264, 494);
    double shake;
    Point On(double u, double v)
    {
        double x = (A.X + (B.X - A.X) * u) * (1 - v) + (D.X + (C.X - D.X) * u) * v;
        double y = (A.Y + (B.Y - A.Y) * u) * (1 - v) + (D.Y + (C.Y - D.Y) * u) * v;
        return new Point(x + shake, y);
    }
    static double Ease(double x) { x = Math.Max(0, Math.Min(1, x)); return x * x * (3 - 2 * x); }
    double R(double a, double b) { return a + (b - a) * rnd.NextDouble(); }

    public void Restart()
    {
        t = 0; told = false; rnd = new Random(11); grains.Clear(); mat.Clear(); flakes.Clear();
        due1 = due2 = due3 = 0; goldOut = goldIn = 0; sandIn = blackIn = 0;
        goldAll = 90 + (int)Math.Min(230, Oz * 2.3);
        int specks = 30 + (int)Math.Min(110, Oz * 1.2);
        for (int i = 0; i < 230; i++) mat.Add(new Spot { X = R(6, 170), Y = R(4, 126), S = R(5, 13), Gold = false });
        for (int i = 0; i < specks; i++) mat.Add(new Spot { X = R(8, 172), Y = R(6, 124), S = R(2.5, 5), Gold = true });
        for (int i = 0; i < 260; i++) flakes.Add(new Point(rnd.NextDouble(), rnd.NextDouble()));
        InvalidateVisual();
    }

    public bool AtResult { get { return t >= ResultAt; } }
    public void SkipToResult() { goldIn = goldAll; grains.Clear(); t = Math.Max(t, ResultAt + 0.7); Tell(); InvalidateVisual(); }
    void Tell() { if (!told && t >= ResultAt) { told = true; if (Finished != null) Finished(this, EventArgs.Empty); } }

    double carry;
    public void Advance(double seconds)
    {
        carry += Math.Min(seconds, 0.1);
        while (carry >= Step) { carry -= Step; Tick(); }
        Tell(); InvalidateVisual();
    }

    void Tick()
    {
        t += Step;
        if (t > ResultAt + 1) return;
        bool runs = t > 0.6 && t < 9.2;
        shake = runs ? Math.Sin(t * 2 * Math.PI * 6) * 3.2 : 0;
        // feed: rinsed off the mat between 0.8 and 3.4 s, over the head box onto the deck between 1.5 and 6 s
        if (t > 0.8 && t < 3.4) { due1 += 150 * Step; while (due1 >= 1) { due1--; Rinse(); } }
        if (t > 1.5 && t < 6.2)
        {
            due2 += 210 * Step; while (due2 >= 1) { due2--; Feed(rnd.NextDouble() < 0.2 ? 1 : 0); }
            due3 += goldAll / 4.7 * Step; while (due3 >= 1 && goldOut < goldAll) { due3--; goldOut++; Feed(2); }
        }
        for (int i = grains.Count - 1; i >= 0; i--)
        {
            var g = grains[i]; bool gone = false;
            if (g.Stage == 0)                         // falling from the mat into the head box
            {
                g.VY += 900 * Step; g.X += g.VX * Step; g.Y += g.VY * Step; gone = g.Y > 372;
            }
            else if (g.Stage == 1)                    // on the deck
            {
                double j = 0.018;
                if (g.Kind == 0) { g.U += R(0.03, 0.17) * Step * 1.3; g.V += g.Goal * Step; }
                else { g.U += (g.Kind == 2 ? 0.33 : 0.29) * Step * R(0.5, 1.5); g.V += (g.Goal - g.V) * 1.5 * Step; }
                g.U += R(-j, j) * 0.12; g.V += R(-j, j) * 0.16;
                if (g.V < 0.03) g.V = 0.03;
                var p = On(g.U, g.V); g.X = p.X; g.Y = p.Y;
                if (g.V >= 1) { g.Stage = 2; g.VX = R(-8, 14); g.VY = 40; }
                else if (g.U >= 1) { g.Stage = g.Kind == 2 ? 3 : 2; g.VX = g.Kind == 2 ? 120 : R(64, 84); g.VY = 20; }
            }
            else if (g.Stage == 2)                    // off the deck into the tailings box or the black-sand pan
            {
                g.VY += 900 * Step; g.X += g.VX * Step; g.Y += g.VY * Step;
                if (g.Y > 556) { gone = true; if (g.Kind == 0) sandIn++; else blackIn++; }
            }
            else                                      // down the chute into the jar
            {
                if (g.X < 806) { g.X += 150 * Step; g.Y = 340 + (g.X - 690) * 0.17 + g.Goal * 20; }
                else { g.VY += 900 * Step; g.X += 60 * Step; g.Y += g.VY * Step; if (g.Y > JarTop(Share) - 4) { gone = true; goldIn++; } }
            }
            if (gone) grains.RemoveAt(i); else grains[i] = g;
        }
        if (t > 9.3) goldIn = goldAll;
    }
    void Rinse()
    {
        bool gold = rnd.NextDouble() < 0.25;
        grains.Add(new Grain { Kind = gold ? 2 : 0, Stage = 0, X = R(66, 226), Y = MatY + Wash * MatH, VX = R(-10, 22), VY = R(0, 60), S = R(2.5, 5), B = gold ? Yellow : (rnd.Next(2) == 0 ? Mud : Water) });
    }
    void Feed(int kind)
    {
        Brush b = kind == 2 ? (rnd.Next(4) == 0 ? Shine : Yellow) : kind == 1 ? Black : new[] { Sand1, Sand2, Sand3 }[rnd.Next(3)];
        grains.Add(new Grain { Kind = kind, Stage = 1, U = R(0.0, 0.06), V = R(0.14, 0.34), S = kind == 0 ? R(3, 5.5) : kind == 1 ? R(2.5, 4) : R(3, 5), B = b,
            Goal = kind == 0 ? R(0.16, 0.55) : kind == 1 ? R(0.42, 0.6) : R(0.05, 0.2) });
    }

    const double MatX = 58, MatY = 226, MatH = 132;
    double Wash { get { return Ease((t - 0.8) / 2.6); } }
    double Share { get { return goldAll == 0 ? 0 : Math.Min(1.0, (double)goldIn / goldAll); } }
    double Full { get { return 0.16 + 0.76 * Math.Min(1, Math.Sqrt(Oz / 150)); } }          // a full Bonanza mat fills it well
    const double JX = 800, JY = 392, JW = 122, JH = 196;
    double JarTop(double share) { return JY + JH - 8 - (JH - 34) * Full * share; }

    static void Poly(DrawingContext dc, Brush b, Pen p, params Point[] pts)
    {
        var g = new StreamGeometry(); using (var c = g.Open()) { c.BeginFigure(pts[0], true, true); c.PolyLineTo(pts, true, true); } g.Freeze(); dc.DrawGeometry(b, p, g);
    }
    void Write(DrawingContext dc, string s, double x, double y, double size, Brush b, Typeface f, bool centre = false, double wide = 0)
    {
        var ft = new FormattedText(s, Culture, FlowDirection.LeftToRight, f, size, b, VisualTreeHelper.GetDpi(this).PixelsPerDip);
        if (wide > 0 && ft.Width > wide) ft.SetFontSize(size * wide / ft.Width);
        dc.DrawText(ft, new Point(centre ? x - ft.Width / 2 : x, y));
    }

    protected override void OnRender(DrawingContext dc)
    {
        if (rnd == null) return;
        dc.DrawRectangle(Brushes.Transparent, null, new Rect(0, 0, ActualWidth, ActualHeight));
        double end = Ease((t - 9.1) / 0.6);
        if (end < 1)
        {
            dc.PushOpacity(1 - end);
            DrawMat(dc); DrawTable(dc);
            dc.Pop();
        }
        dc.PushTransform(new TranslateTransform(-660 * end, -92 * end));
        dc.PushTransform(new ScaleTransform(1 + 0.42 * end, 1 + 0.42 * end, JX + JW / 2, JY + JH / 2));
        DrawJar(dc);
        dc.Pop(); dc.Pop();
        double show = Ease((t - ResultAt) / 0.5);
        if (show > 0)
        {
            double n = Ease((t - ResultAt) / 0.9);
            dc.PushOpacity(show);
            Write(dc, TextOz, 372, 226, 22, Dust, Light);
            Write(dc, (Oz * n).ToString("N2", Culture) + " oz", 370, 242, 84, Yellow, Face, false, 570);
            dc.DrawRectangle(Soil, null, new Rect(372, 352, 560, 3));
            if (Per100 >= 0)
            {
                Write(dc, TextM3, 372, 372, 20, Dust, Light, false, 270);
                Write(dc, (M3 * n).ToString("N0", Culture) + " m\u00B3", 372, 394, 44, Cream, Face, false, 262);
                Write(dc, TextPer100, 662, 372, 20, Dust, Light, false, 270);
                Write(dc, (Per100 * n).ToString("N1", Culture) + " oz", 662, 394, 44, Cream, Face, false, 262);
            }
            else Write(dc, TextNoM3, 372, 386, 20, Dust, Light, false, 560);
            Write(dc, TextMoney, 372, 472, 20, Dust, Light, false, 560);
            Write(dc, Money, 372, 494, 44, Cream, Face, false, 560);
            dc.Pop();
        }
        else if (t < 9.1)
        {
            // which step is running, in the free corner
            int k = t < 2.6 ? 0 : t < 6.2 ? 1 : 2; string[] steps = { Text1, Text2, Text3 };
            for (int i = 0; i < 3; i++) Write(dc, steps[i], 612, 124 + i * 40, 28, i == k ? Yellow : Soil2, Face, false, 250);
        }
        Write(dc, Hint, show > 0 ? 372 : 60, 584, 17, Dust, Light, false, 190);
    }

    void DrawMat(DrawingContext dc)
    {
        // hung from a rail, the spray bar runs down it; clean above the bar, still loaded below
        double y = MatY + Wash * MatH;
        dc.DrawLine(PipePen, new Point(44, MatY - 8), new Point(248, MatY - 8)); dc.DrawLine(PipeIn, new Point(44, MatY - 8), new Point(248, MatY - 8));
        var r = new Rect(MatX, MatY, 180, MatH);
        dc.DrawRectangle(MatClean, Line4, r);
        for (double k = 10; k < MatH - 4; k += 11) dc.DrawLine(RibPen, new Point(MatX + 5, MatY + k), new Point(MatX + 175, MatY + k));
        dc.PushClip(new RectangleGeometry(new Rect(MatX, y, 180, Math.Max(0, MatY + MatH - y))));
        foreach (var s in mat) if (!s.Gold) dc.DrawEllipse(((int)(s.S * 10)) % 2 == 0 ? Mud : MudDark, null, new Point(MatX + 2 + s.X, MatY + s.Y), s.S, s.S * 0.6);
        foreach (var s in mat) if (s.Gold) dc.DrawRectangle(Yellow, null, new Rect(MatX + s.X, MatY + s.Y, s.S, s.S * 0.8));
        dc.Pop();
        if (t > 0.5 && t < 3.6)
        {
            for (int i = 0; i < 15; i++)
            {
                double x = 64 + i * 12, o = (t * 5 + i * 0.37) % 1;
                dc.DrawLine(WaterPen, new Point(x, y + o * 14), new Point(x, y + 9 + o * 14));
            }
            dc.DrawLine(PipePen, new Point(40, y - 4), new Point(254, y - 4)); dc.DrawLine(PipeIn, new Point(40, y - 4), new Point(254, y - 4));
        }
        // head box below, its lip over the table
        foreach (var g in grains) if (g.Stage == 0) dc.DrawRectangle(g.B, null, new Rect(g.X, g.Y, g.S, g.S));
        Poly(dc, Soil, Line4, new Point(44, 366), new Point(254, 366), new Point(254, 398), new Point(60, 398));
    }

    void DrawTable(DrawingContext dc)
    {
        foreach (var x in new[] { 316.0, 664.0 }) { dc.DrawLine(LegPen, new Point(x, 440), new Point(x, 588)); dc.DrawLine(LegIn, new Point(x, 440), new Point(x, 588)); }
        Point a = On(0, 0), b = On(1, 0), c = On(1, 1), d = On(0, 1);
        Poly(dc, DeckEdge, Line4, d, c, new Point(c.X, c.Y + 16), new Point(d.X, d.Y + 16));
        Poly(dc, Deck, Line4, a, b, c, d);
        for (int i = 0; i < 9; i++) { double v = 0.14 + i * 0.085; dc.DrawLine(RifflePen, On(0.02, v), On(0.94 - i * 0.075, v)); }
        if (t > 0.6 && t < 9.2)
            for (int i = 0; i < 7; i++) { double v = (t * 0.5 + i / 7.0) % 1; dc.DrawLine(P(Film, 9), On(0.05 + v * 0.05, v * 0.93 + 0.03), On(0.97, v * 0.93 + 0.03)); }
        // lip from the head box onto the deck's left edge
        Poly(dc, Steel, Line3, new Point(252, 372), new Point(304, 382), new Point(300, 402), new Point(252, 396));
        // chute to the jar
        Poly(dc, Steel, Line3, new Point(686, 332), new Point(808, 353), new Point(812, 368), new Point(692, 357));
        foreach (var g in grains) if (g.Stage != 0) dc.DrawRectangle(g.B, null, new Rect(g.X - g.S / 2, g.Y - g.S / 2, g.S, g.S * 0.85));
        // tailings box in front, black-sand pan at the right
        double h = 26 * Math.Min(1, sandIn / 620);
        Poly(dc, Sand2, null, new Point(268, 578), new Point(268, 566 - h * 0.6), new Point(420, 566 - h), new Point(560, 566 - h * 0.8), new Point(700, 566 - h * 0.3), new Point(700, 578));
        Poly(dc, Soil, Line4, new Point(254, 560), new Point(714, 560), new Point(704, 594), new Point(264, 594));
        double k = 14 * Math.Min(1, blackIn / 170);
        Poly(dc, Black, null, new Point(732, 572), new Point(738, 568 - k), new Point(774, 568 - k), new Point(782, 572));
        Poly(dc, Steel, Line4, new Point(724, 564), new Point(788, 564), new Point(778, 594), new Point(734, 594));
    }

    void DrawJar(DrawingContext dc)
    {
        var body = new RectangleGeometry(new Rect(JX, JY, JW, JH), 20, 20);
        dc.DrawGeometry(Glass, null, body);
        double top = JarTop(Share), low = JY + JH - 5;
        if (goldIn > 0)
        {
            dc.PushClip(new RectangleGeometry(new Rect(JX + 5, JY + 5, JW - 10, JH - 10), 16, 16));
            Poly(dc, Amber, null, new Point(JX, low), new Point(JX, top + 7), new Point(JX + 30, top + 1), new Point(JX + 66, top - 5), new Point(JX + 96, top + 2), new Point(JX + JW, top + 8), new Point(JX + JW, low));
            foreach (var f in flakes)
            {
                double x = JX + 6 + f.X * (JW - 16), y = top + 6 + f.Y * (JH - 20); if (y > low) continue;
                dc.DrawRectangle(((int)(f.X * 100)) % 3 == 0 ? Shine : Yellow, null, new Rect(x, y, 6, 4));
            }
            dc.Pop();
        }
        dc.DrawRoundedRectangle(null, GlassPen, new Rect(JX, JY, JW, JH), 20, 20);
        dc.DrawRoundedRectangle(null, GlassPen, new Rect(JX + 10, JY - 14, JW - 20, 14), 5, 5);
        dc.DrawRoundedRectangle(Glint, null, new Rect(JX + 13, JY + 18, 7, 70), 3, 3);
        // paper label with the running count
        dc.PushTransform(new RotateTransform(-2, JX + JW / 2, JY + 128));
        dc.DrawRectangle(Cream, Line3, new Rect(JX + 14, JY + 104, JW - 28, 46));
        Write(dc, (Oz * Share).ToString("N1", Culture), JX + JW / 2, JY + 104, 27, Bark, Face, true, JW - 36);
        Write(dc, "oz", JX + JW / 2, JY + 130, 14, Bark, Light, true);
        dc.Pop();
    }
}
