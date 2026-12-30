// The wash-up: the mat is rinsed, the shaker table parts sand from gold, the jar fills, then the result.
// The machines are pictures in src\art, rendered from art\scene.py. Sand, gold and water are moved and drawn here.
// It only reads those pictures: no other files, no network. PowerShell compiles this text when the window opens (Add-Type).
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Imaging;

public class GoldScene : FrameworkElement
{
    // What to show, set before Restart
    public double Oz, M3, Per100;                 // Per100 below 0: not known
    public string Money = "", TextOz = "", TextM3 = "", TextPer100 = "", TextMoney = "", TextNoM3 = "", Text1 = "", Text2 = "", Text3 = "", Hint = "";
    public CultureInfo Culture = CultureInfo.InvariantCulture;
    public event EventHandler Finished;           // the result stands

    public const double ResultAt = 9.6;
    const double Step = 1.0 / 60;
    double t, carry; bool told; Random rnd;
    double due1, due2, due3; int goldOut, goldIn, goldAll; double sandIn, blackIn;

    enum At { Mat, Catch, Deck, Fall, Chute, Jar }
    struct Grain { public int Kind; public At Where; public double U, V, X, Y, VX, VY, S, Goal; public Brush B; }
    readonly List<Grain> grains = new List<Grain>();

    // ------------------------------------------------------------ pictures and places, from src\art
    class Layer { public BitmapSource Image; public Rect Box; }
    readonly Dictionary<string, Layer> layers = new Dictionary<string, Layer>();
    readonly Dictionary<string, Point[]> marks = new Dictionary<string, Point[]>();
    readonly int levels;
    readonly Point A, B, C, D, chute0, chute1, catch0, catch1, launder0, launder1, pan, mouth;
    readonly Rect jar;

    public GoldScene(string folder)
    {
        foreach (var line in File.ReadAllLines(Path.Combine(folder, "marks.txt")))
        {
            var w = line.Split(' '); if (w.Length < 3) continue;
            var n = new double[w.Length - 2]; for (int i = 0; i < n.Length; i++) n[i] = double.Parse(w[i + 2], CultureInfo.InvariantCulture);
            if (w[0] == "layer")
            {
                var b = new BitmapImage(); b.BeginInit(); b.CacheOption = BitmapCacheOption.OnLoad; b.UriSource = new Uri(Path.Combine(folder, w[1] + ".png")); b.EndInit(); b.Freeze();
                layers[w[1]] = new Layer { Image = b, Box = new Rect(n[0], n[1], n[2], n[3]) };
            }
            else if (n.Length == 1) levels = (int)n[0];
            else { var p = new Point[n.Length / 2]; for (int i = 0; i < p.Length; i++) p[i] = new Point(n[2 * i], n[2 * i + 1]); marks[w[1]] = p; }
        }
        var d = marks["deck"]; A = d[0]; B = d[1]; C = d[2]; D = d[3];
        chute0 = marks["chute"][0]; chute1 = marks["chute"][1]; catch0 = marks["catch"][0]; catch1 = marks["catch"][1];
        launder0 = marks["launder"][0]; launder1 = marks["launder"][1]; pan = marks["pan"][0]; mouth = marks["jarTop"][0]; jar = layers["jar00"].Box;
        RenderOptions.SetBitmapScalingMode(this, BitmapScalingMode.HighQuality);
    }

    static Brush Br(string hex) { var b = (Brush)new BrushConverter().ConvertFromString(hex); b.Freeze(); return b; }
    static Pen P(Brush b, double w) { var p = new Pen(b, w); p.LineJoin = PenLineJoin.Round; p.StartLineCap = p.EndLineCap = PenLineCap.Round; p.Freeze(); return p; }
    static readonly Brush Bark = Br("#2B1A10"), Night = Br("#120A05"), Soil = Br("#4A3120"), Soil2 = Br("#8A6748"), Dust = Br("#B99A74"), Cream = Br("#F4E6CC"), Yellow = Br("#F5C31C"),
        Shade = Br("#70100804"), Air = Br("#22DCEFF5"), Mud = Br("#7A5230"), Black = Br("#14100E");
    static readonly Brush[] Sands = { Br("#D2A768"), Br("#B98A4F"), Br("#E2C48F"), Br("#9C7040") }, Golds = { Br("#FFC21E"), Br("#FFD75A"), Br("#F2A80C"), Br("#FFEFA6") };
    static readonly Pen Glint = P(Br("#80FFFFFF"), 3.5), Spray = P(Br("#CFEFFF"), 1.8), Film = P(Br("#26E6FAFF"), 7), Film2 = P(Br("#50F4FDFF"), 1.6);
    static readonly Typeface Face = new Typeface(new FontFamily("Bahnschrift, Segoe UI"), FontStyles.Normal, FontWeights.Bold, FontStretches.Normal);
    static readonly Typeface Light = new Typeface(new FontFamily("Bahnschrift, Segoe UI"), FontStyles.Normal, FontWeights.Normal, FontStretches.Normal);

    double shake;                                 // the deck's stroke, along its length
    Point On(double u, double v)                  // u along the deck, v from its back to its front edge
    {
        return new Point(A.X + (B.X - A.X) * u + (D.X - A.X) * v + shake, A.Y + (B.Y - A.Y) * u + (D.Y - A.Y) * v + shake * (B.Y - A.Y) / (B.X - A.X));
    }
    static Point Mix(Point a, Point b, double k) { return new Point(a.X + (b.X - a.X) * k, a.Y + (b.Y - a.Y) * k); }
    static double Ease(double x) { x = Math.Max(0, Math.Min(1, x)); return x * x * (3 - 2 * x); }
    double R(double a, double b) { return a + (b - a) * rnd.NextDouble(); }

    public void Restart()
    {
        t = carry = 0; told = false; rnd = new Random(11); grains.Clear();
        due1 = due2 = due3 = 0; goldOut = goldIn = 0; sandIn = blackIn = 0;
        goldAll = 110 + (int)Math.Min(260, Oz * 2.6);
        InvalidateVisual();
    }
    public bool AtResult { get { return t >= ResultAt; } }
    public void SkipToResult() { goldIn = goldAll; grains.Clear(); t = Math.Max(t, ResultAt + 0.95); Tell(); InvalidateVisual(); }
    void Tell() { if (!told && t >= ResultAt) { told = true; if (Finished != null) Finished(this, EventArgs.Empty); } }
    public void Advance(double seconds)
    {
        carry += Math.Min(seconds, 0.1);
        while (carry >= Step) { carry -= Step; Tick(); }
        Tell(); InvalidateVisual();
    }

    double Wash { get { return Ease((t - 0.7) / 2.7); } }
    double Share { get { return goldAll == 0 ? 0 : Math.Min(1.0, (double)goldIn / goldAll); } }
    double Full { get { return 0.14 + 0.86 * Math.Min(1, Math.Sqrt(Oz / 150)); } }       // a full Bonanza mat fills it well

    void Tick()
    {
        t += Step;
        if (t > ResultAt + 1.2) return;
        shake = t > 0.5 && t < 9.2 ? Math.Sin(t * 2 * Math.PI * 5.5) * 2.6 : 0;
        // rinsed off the mat, then down the launder and onto the deck
        if (t > 0.7 && t < 3.4) { due1 += 170 * Step; while (due1 >= 1) { due1--; Rinse(); } }
        if (t > 1.3 && t < 6.0)
        {
            due2 += 230 * Step; while (due2 >= 1) { due2--; Feed(rnd.NextDouble() < 0.2 ? 1 : 0); }
            due3 += goldAll / 4.5 * Step; while (due3 >= 1 && goldOut < goldAll) { due3--; goldOut++; Feed(2); }
        }
        for (int i = grains.Count - 1; i >= 0; i--)
        {
            var g = grains[i]; bool gone = false; Point p;
            switch (g.Where)
            {
                case At.Mat: g.VY += 800 * Step; g.X += g.VX * Step; g.Y += g.VY * Step; gone = g.Y > g.Goal; break;
                case At.Catch:
                    g.U += Step / 0.45; p = Mix(catch0, catch1, g.U); g.X = p.X; g.Y = p.Y + g.V;
                    if (g.U >= 1) { g.Where = At.Deck; g.U = R(0.03, 0.08); g.V = R(0.14, 0.27); }
                    break;
                case At.Deck:
                    if (g.Kind == 0) { g.U += R(0.05, 0.23) * Step; g.V += g.Goal * Step; }
                    else { g.U += (g.Kind == 2 ? 0.34 : 0.30) * Step * R(0.5, 1.5); g.V += (g.Goal - g.V) * 1.4 * Step; }
                    g.U += R(-0.0025, 0.0025); g.V = Math.Max(0.04, g.V + R(-0.003, 0.003));
                    p = On(g.U, g.V); g.X = p.X; g.Y = p.Y;
                    if (g.V >= 1) { g.Where = At.Fall; g.VX = R(-6, 14); g.VY = 30; }
                    else if (g.U >= 1) { if (g.Kind == 2) { g.Where = At.Chute; g.U = 0; g.V = R(-4, 4); } else { g.Where = At.Fall; g.VX = R(75, 105); g.VY = -10; } }
                    break;
                case At.Fall:                     // into the launder in front or the pan for the black sand
                    g.VY += 900 * Step; g.X += g.VX * Step; g.Y += g.VY * Step;
                    double floor = g.Kind == 0 && g.X < pan.X - 30 ? Mix(launder0, launder1, (g.X - launder0.X) / (launder1.X - launder0.X)).Y + 6 : pan.Y;
                    if (g.Y > floor) { gone = true; if (g.Kind == 0) sandIn++; else blackIn++; }
                    break;
                case At.Chute:
                    g.U += Step / 0.55; p = Mix(chute0, chute1, g.U); g.X = p.X; g.Y = p.Y + g.V;
                    if (g.U >= 1) { g.Where = At.Jar; g.VX = R(42, 62); g.VY = 20; }
                    break;
                default:
                    g.VY += 900 * Step; g.X += g.VX * Step; g.Y += g.VY * Step;
                    if (g.Y > JarSurface) { gone = true; goldIn++; }
                    break;
            }
            if (gone) grains.RemoveAt(i); else grains[i] = g;
        }
        if (t > 9.3) goldIn = goldAll;
    }
    double JarSurface { get { return Mix(marks["jarFloor"][0], marks["jarFull"][0], Full * Share).Y - 14; } }
    Point OnMat(double x, double z) { var m = marks["mat"]; return Mix(Mix(m[0], m[1], x), Mix(m[3], m[2], x), z); }
    void Rinse()
    {
        double x = R(0.03, 0.97); var p = OnMat(x, Math.Min(1, Wash + 0.05)); int kind = rnd.NextDouble() < 0.22 ? 2 : 0;
        grains.Add(new Grain { Kind = kind, Where = At.Mat, X = p.X, Y = p.Y, VX = R(-14, 14), VY = R(0, 50), S = R(2, 4.2), Goal = OnMat(x, 1).Y + 12, B = kind == 2 ? Golds[rnd.Next(4)] : Mud });
    }
    void Feed(int kind)
    {
        grains.Add(new Grain { Kind = kind, Where = At.Catch, U = 0, V = R(-4, 4), S = kind == 0 ? R(2.2, 4.4) : kind == 1 ? R(1.8, 3.2) : R(2.4, 4.4),
            B = kind == 2 ? Golds[rnd.Next(4)] : kind == 1 ? Black : Sands[rnd.Next(4)], Goal = kind == 0 ? R(0.17, 0.55) : kind == 1 ? R(0.42, 0.62) : R(0.06, 0.17) });
    }

    // ------------------------------------------------------------ drawing
    void Show(DrawingContext dc, string name) { var l = layers[name]; dc.DrawImage(l.Image, l.Box); }
    static void Poly(DrawingContext dc, Brush b, Pen p, params Point[] pts)
    {
        var g = new StreamGeometry(); using (var c = g.Open()) { c.BeginFigure(pts[0], true, true); c.PolyLineTo(pts, true, true); } g.Freeze(); dc.DrawGeometry(b, p, g);
    }
    static Geometry Area(params Point[] pts) { var g = new StreamGeometry(); using (var c = g.Open()) { c.BeginFigure(pts[0], true, true); c.PolyLineTo(pts, true, true); } g.Freeze(); return g; }
    void Write(DrawingContext dc, string s, double x, double y, double size, Brush b, Typeface f, bool centre = false, double wide = 0)
    {
        var ft = new FormattedText(s, Culture, FlowDirection.LeftToRight, f, size, b, VisualTreeHelper.GetDpi(this).PixelsPerDip);
        if (wide > 0 && ft.Width > wide) ft.SetFontSize(size * wide / ft.Width);
        dc.DrawText(ft, new Point(centre ? x - ft.Width / 2 : x, y));
    }
    void Grains(DrawingContext dc, params At[] where)
    {
        foreach (var g in grains) if (g.Where == At.Deck && Array.IndexOf(where, At.Deck) >= 0) dc.DrawRectangle(Shade, null, new Rect(g.X - g.S / 2 + 1.2, g.Y - g.S / 2 + 1.6, g.S + 0.6, g.S * 0.9));
        foreach (var g in grains) if (Array.IndexOf(where, g.Where) >= 0) dc.DrawRectangle(g.B, null, new Rect(g.X - g.S / 2, g.Y - g.S / 2, g.S, g.S * 0.85));
    }

    protected override void OnRender(DrawingContext dc)
    {
        if (rnd == null) return;
        dc.DrawRectangle(Brushes.Transparent, null, new Rect(0, 0, ActualWidth, ActualHeight));
        double end = Ease((t - 9.1) / 0.6);
        if (end < 1) { dc.PushOpacity(1 - end); DrawRoom(dc); dc.Pop(); }
        double show = Ease((t - ResultAt) / 0.5);

        // the jar walks to the left and grows
        double size = 1 + 0.95 * end; var from = new Point(jar.X + jar.Width / 2, jar.Y + jar.Height / 2);
        dc.PushTransform(new TranslateTransform((198 - from.X) * end, (404 - from.Y) * end)); dc.PushTransform(new ScaleTransform(size, size, from.X, from.Y));
        DrawJar(dc);
        dc.Pop(); dc.Pop();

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
            int k = t < 2.6 ? 0 : t < 6.2 ? 1 : 2; string[] steps = { Text1, Text2, Text3 };
            for (int i = 0; i < 3; i++) Write(dc, steps[i], 612, 108 + i * 37, 27, i == k ? Yellow : Soil2, Face, false, 250);
        }
        Write(dc, Hint, show > 0 ? 372 : 60, 588, 17, Dust, Light, false, 190);
    }

    void DrawRoom(DrawingContext dc)
    {
        bool runs = t > 0.5 && t < 9.2;
        Show(dc, "base");

        // the mat: clean above the spray bar, still loaded below it
        double w = Wash; Show(dc, "matclean");
        if (w < 1)
        {
            dc.PushClip(Area(OnMat(-0.1, w), OnMat(1.1, w), OnMat(1.1, 1.2), OnMat(-0.1, 1.2))); Show(dc, "matfull"); dc.Pop();
        }
        Grains(dc, At.Mat);
        Point top = OnMat(0, 0), now = OnMat(0, w * 0.96);
        if (runs && t < 3.7)
            for (int i = 0; i < 22; i++)
            {
                var p = OnMat(0.03 + i * 0.0447, w * 0.96); double o = (t * 5 + i * 0.37) % 1;
                dc.DrawLine(Spray, new Point(p.X, p.Y + 2 + o * 13), new Point(p.X, p.Y + 10 + o * 13));
            }
        dc.PushTransform(new TranslateTransform(now.X - top.X, now.Y - top.Y)); Show(dc, "bar"); dc.Pop();

        Show(dc, "launder");
        // heaps rise behind the launder's front wall and in the pan
        double h = Math.Min(1, sandIn / 760), k = Math.Min(1, blackIn / 170);
        if (h > 0) { dc.PushClip(Area(new Point(launder0.X - 20, 400), new Point(launder1.X + 20, 400), new Point(launder1.X + 20, launder1.Y + 28), new Point(launder0.X - 20, launder0.Y + 34))); dc.PushTransform(new TranslateTransform(0, 30 * (1 - h))); dc.PushOpacity(Math.Min(1, h * 6)); Show(dc, "sandheap"); dc.Pop(); dc.Pop(); dc.Pop(); }
        if (k > 0) { dc.PushTransform(new ScaleTransform(0.35 + 0.65 * k, 0.35 + 0.65 * k, pan.X, pan.Y + 2)); Show(dc, "blackheap"); dc.Pop(); }

        // the deck, water running down it
        dc.PushTransform(new TranslateTransform(shake, shake * (B.Y - A.Y) / (B.X - A.X))); Show(dc, "deck"); dc.Pop();
        if (runs)
        {
            foreach (var n in marks["nozzles"])
                for (int i = 0; i < 2; i++) { double o = (t * 4 + n.X * 0.13 + i * 0.5) % 1; dc.DrawLine(Spray, new Point(n.X + 1, n.Y + 1 + o * 16), new Point(n.X + 1, n.Y + 7 + o * 16)); }
            dc.PushClip(Area(On(0.005, 0.03), On(0.995, 0.03), On(0.995, 0.99), On(0.005, 0.99)));
            for (int i = 0; i < 8; i++)
            {
                double v = (t * 0.45 + i / 8.0) % 1, bend = Math.Sin(t * 2 + i) * 0.012;
                var line = new StreamGeometry();
                using (var c = line.Open()) { c.BeginFigure(On(0.02, v), false, false); for (int j = 1; j <= 8; j++) c.LineTo(On(0.02 + j * 0.12, v + bend * Math.Sin(j * 1.7 + i)), true, true); }
                line.Freeze(); dc.DrawGeometry(null, i % 2 == 0 ? Film : Film2, line);
            }
            dc.Pop();
        }
        Show(dc, "catch"); Show(dc, "chute");
        Grains(dc, At.Catch, At.Deck, At.Fall, At.Chute);
        Show(dc, "front");
    }

    void DrawJar(DrawingContext dc)
    {
        // two neighbouring fill levels, the upper one fading in
        double level = Full * Share * levels; int low = (int)Math.Floor(level); double part = level - low; if (goldIn > 0 && low == 0) { low = 1; part = 0; }
        dc.PushOpacity(1 - Share); dc.DrawRoundedRectangle(Air, null, new Rect(jar.X + 4, jar.Y + 32, jar.Width - 8, jar.Height - 38), 26, 26); dc.Pop();
        Grains(dc, At.Jar);
        var a = layers["jar" + Math.Min(levels, low).ToString("00")]; dc.DrawImage(a.Image, a.Box);
        if (part > 0.02 && low < levels) { dc.PushOpacity(part); var b = layers["jar" + (low + 1).ToString("00")]; dc.DrawImage(b.Image, b.Box); dc.Pop(); }
        dc.DrawLine(Glint, new Point(jar.X + 14, jar.Y + 66), new Point(jar.X + 14, jar.Y + 120)); dc.DrawLine(Glint, new Point(jar.X + 14, jar.Y + 130), new Point(jar.X + 14, jar.Y + 134));
        double x = jar.X + jar.Width / 2, y = jar.Y + jar.Height * 0.60;
        dc.PushTransform(new RotateTransform(-3, x, y + 18));
        dc.DrawRectangle(Shade, null, new Rect(x - 34, y + 2, 72, 37)); dc.DrawRectangle(Cream, P(Night, 1.8), new Rect(x - 36, y, 72, 36));
        Write(dc, (Oz * Share).ToString("N1", Culture), x, y, 21, Bark, Face, true, 62);
        Write(dc, "oz", x, y + 20, 11, Bark, Light, true);
        dc.Pop();
    }
}
