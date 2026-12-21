<#
    SXTh3us Tweaks - pos-formatacao para Windows 11 (PowerShell + WPF)
    https://github.com/SXTheus/SXTh3us-Tweaks

    Uso (PowerShell):
        irm https://raw.githubusercontent.com/SXTheus/SXTh3us-Tweaks/main/SXTh3us-Tweaks.ps1 | iex
    Ou de dois cliques em SXTh3us-Tweaks.cmd (na mesma pasta deste arquivo).

    - Pede Administrador sozinho e abre no Windows PowerShell 5.1 (STA, 64 bits).
    - Antes de mudar qualquer coisa, cria um ponto de restauracao e guarda o valor anterior de
      cada ajuste em %ProgramData%\SXTh3us\undo (Ferramentas > Desfazer ajustes).
    - Log de cada execucao em %ProgramData%\SXTh3us\logs.
    - Salve este arquivo como UTF-8 SEM BOM (o irm | iex falha com BOM).

    Licenca MIT. Projeto independente, sem afiliacao com Microsoft, NVIDIA ou AMD.
#>

$SXApp = {

# ============================== CONFIGURACAO ==============================
$SXConfig = @{
    AppName      = 'SXTh3us Tweaks'
    Version      = '1.0'
    # Link do repositorio (botao GitHub na aba Sobre). Vazio = o botao avisa "em breve".
    GitHubUrl    = 'https://github.com/SXTheus/SXTh3us-Tweaks'
    DataDir      = Join-Path $env:ProgramData 'SXTh3us'
    InstallDir   = Join-Path $env:ProgramFiles 'SXTh3us'
    SettingsFile = Join-Path $env:APPDATA 'SXTh3us\settings.json'
    WallpaperDir = Join-Path ([Environment]::GetFolderPath('MyPictures')) 'SXTh3us'
}
$SXTitle = '{0} v{1}' -f $SXConfig.AppName, $SXConfig.Version
# =========================================================================

$ErrorActionPreference = 'Stop'
try {

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Drawing

$NativeSrc = @'
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;

public static class SXNative {
    [StructLayout(LayoutKind.Sequential)]
    public struct ANIMATIONINFO { public uint cbSize; public int iMinAnimate; }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    public struct DISPLAY_DEVICE {
        public int cb;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string DeviceName;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceString;
        public int StateFlags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceID;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceKey;
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    public struct DEVMODE {
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmDeviceName;
        public ushort dmSpecVersion;
        public ushort dmDriverVersion;
        public ushort dmSize;
        public ushort dmDriverExtra;
        public uint dmFields;
        public int dmPositionX;
        public int dmPositionY;
        public uint dmDisplayOrientation;
        public uint dmDisplayFixedOutput;
        public short dmColor;
        public short dmDuplex;
        public short dmYResolution;
        public short dmTTOption;
        public short dmCollate;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmFormName;
        public ushort dmLogPixels;
        public uint dmBitsPerPel;
        public uint dmPelsWidth;
        public uint dmPelsHeight;
        public uint dmDisplayFlags;
        public uint dmDisplayFrequency;
        public uint dmICMMethod;
        public uint dmICMIntent;
        public uint dmMediaType;
        public uint dmDitherType;
        public uint dmReserved1;
        public uint dmReserved2;
        public uint dmPanningWidth;
        public uint dmPanningHeight;
    }

    [DllImport("user32.dll", EntryPoint = "SystemParametersInfoW", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern bool SpiString(uint action, uint uiParam, string pvParam, uint flags);
    [DllImport("user32.dll", EntryPoint = "SystemParametersInfoW", SetLastError = true)]
    static extern bool SpiAnim(uint action, uint uiParam, ref ANIMATIONINFO pvParam, uint flags);
    [DllImport("user32.dll", EntryPoint = "SystemParametersInfoW", SetLastError = true)]
    static extern bool SpiPtr(uint action, uint uiParam, IntPtr pvParam, uint flags);
    [DllImport("user32.dll", EntryPoint = "SystemParametersInfoW", SetLastError = true)]
    static extern bool SpiInts(uint action, uint uiParam, int[] pvParam, uint flags);
    [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern IntPtr SendMessageTimeout(IntPtr hWnd, uint msg, UIntPtr wParam, string lParam, uint flags, uint timeout, out UIntPtr result);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    static extern bool EnumDisplayDevices(string lpDevice, uint iDevNum, ref DISPLAY_DEVICE lpDisplayDevice, uint dwFlags);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    static extern bool EnumDisplaySettings(string deviceName, int modeNum, ref DEVMODE devMode);
    [DllImport("dwmapi.dll")]
    static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int value, int size);
    [DllImport("shell32.dll")]
    static extern void SHChangeNotify(int eventId, uint flags, IntPtr item1, IntPtr item2);

    const uint Update = 0x01 | 0x02;

    public static bool SetWallpaper(string path) { return SpiString(0x0014, 0, path, Update); }
    public static void SetMinAnimate(bool on) {
        ANIMATIONINFO ai = new ANIMATIONINFO();
        ai.cbSize = (uint)Marshal.SizeOf(typeof(ANIMATIONINFO));
        ai.iMinAnimate = on ? 1 : 0;
        SpiAnim(0x0049, ai.cbSize, ref ai, Update);
    }
    public static void SetPv(uint action, int value) { SpiPtr(action, 0, new IntPtr(value), Update); }
    public static void SetUi(uint action, uint value) { SpiPtr(action, value, IntPtr.Zero, Update); }
    // SPI_SETMOUSE: { limiar 1, limiar 2, aceleracao } (0, 0, 0 = sem "Aprimorar precisao do ponteiro")
    public static void SetMouseAccel(int t1, int t2, int accel) { SpiInts(0x0004, 0, new int[] { t1, t2, accel }, Update); }
    public static void Broadcast(string area) {
        UIntPtr r;
        SendMessageTimeout(new IntPtr(0xFFFF), 0x001A, UIntPtr.Zero, area, 0x0002, 2000, out r);
    }
    // avisa o Explorer que configuracoes de exibicao de arquivos mudaram
    public static void RefreshShell() { SHChangeNotify(0x08000000, 0x1000, IntPtr.Zero, IntPtr.Zero); }
    // Windows 11: moldura escura, cantos arredondados e borda grafite (no Windows 10 nao faz nada)
    public static void StyleWindow(IntPtr hwnd, int borderColorRef) {
        int v = 1; DwmSetWindowAttribute(hwnd, 20, ref v, 4);
        v = 2; DwmSetWindowAttribute(hwnd, 33, ref v, 4);
        v = borderColorRef; DwmSetWindowAttribute(hwnd, 34, ref v, 4);
    }
    static DEVMODE NewMode() { DEVMODE d = new DEVMODE(); d.dmSize = (ushort)Marshal.SizeOf(typeof(DEVMODE)); return d; }
    // um item por monitor ligado: "largura|altura|Hz atual|Hz maximo nessa resolucao|principal (1/0)"; o principal vem primeiro
    public static string[] Displays() {
        List<string> list = new List<string>();
        DISPLAY_DEVICE dd = new DISPLAY_DEVICE();
        dd.cb = Marshal.SizeOf(typeof(DISPLAY_DEVICE));
        for (uint i = 0; EnumDisplayDevices(null, i, ref dd, 0); i++) {
            if ((dd.StateFlags & 1) != 0) {
                DEVMODE cur = NewMode();
                if (EnumDisplaySettings(dd.DeviceName, -1, ref cur)) {
                    uint max = cur.dmDisplayFrequency;
                    DEVMODE m = NewMode();
                    for (int k = 0; EnumDisplaySettings(dd.DeviceName, k, ref m); k++) {
                        if (m.dmPelsWidth == cur.dmPelsWidth && m.dmPelsHeight == cur.dmPelsHeight && m.dmDisplayFrequency > max) max = m.dmDisplayFrequency;
                    }
                    bool primary = (dd.StateFlags & 4) != 0;
                    string s = cur.dmPelsWidth + "|" + cur.dmPelsHeight + "|" + cur.dmDisplayFrequency + "|" + max + "|" + (primary ? "1" : "0");
                    if (primary) list.Insert(0, s); else list.Add(s);
                }
            }
            dd.cb = Marshal.SizeOf(typeof(DISPLAY_DEVICE));
        }
        return list.ToArray();
    }
}

public static class SXMem {
    [StructLayout(LayoutKind.Sequential)]
    public class MEMORYSTATUSEX {
        public uint dwLength = 64;
        public uint dwMemoryLoad;
        public ulong ullTotalPhys;
        public ulong ullAvailPhys;
        public ulong ullTotalPageFile;
        public ulong ullAvailPageFile;
        public ulong ullTotalVirtual;
        public ulong ullAvailVirtual;
        public ulong ullAvailExtendedVirtual;
    }
    [DllImport("kernel32.dll")]
    static extern bool GlobalMemoryStatusEx([In, Out] MEMORYSTATUSEX m);
    [DllImport("ntdll.dll")]
    static extern int NtSetSystemInformation(int infoClass, IntPtr info, int length);
    [DllImport("ntdll.dll")]
    static extern int NtQuerySystemInformation(int infoClass, IntPtr info, int length, out int returnLength);
    [DllImport("ntdll.dll")]
    static extern int RtlAdjustPrivilege(int privilege, [MarshalAs(UnmanagedType.U1)] bool enable,
        [MarshalAs(UnmanagedType.U1)] bool currentThread, [MarshalAs(UnmanagedType.U1)] out bool wasEnabled);

    const int SystemMemoryListInformation = 80;

    // { total, disponivel } em bytes
    public static ulong[] Status() {
        MEMORYSTATUSEX m = new MEMORYSTATUSEX();
        GlobalMemoryStatusEx(m);
        return new ulong[] { m.ullTotalPhys, m.ullAvailPhys };
    }
    // SeProfileSingleProcessPrivilege (13) e SeIncreaseQuotaPrivilege (5)
    public static int EnablePrivileges() {
        bool was;
        int a = RtlAdjustPrivilege(13, true, false, out was);
        int b = RtlAdjustPrivilege(5, true, false, out was);
        return a != 0 ? a : b;
    }
    static int Command(int command) {
        IntPtr p = Marshal.AllocHGlobal(4);
        try { Marshal.WriteInt32(p, command); return NtSetSystemInformation(SystemMemoryListInformation, p, 4); }
        finally { Marshal.FreeHGlobal(p); }
    }
    public static int EmptyWorkingSets() { return Command(2); }
    public static int FlushModifiedList() { return Command(3); }
    public static int PurgeStandbyList() { return Command(4); }

    // [0] zero, [1] livre, [2] modificada, [3] modificada sem gravacao, [4] defeituosa, [5..12] standby por prioridade
    public static long[] Query() {
        int count = 22;
        int size = count * IntPtr.Size;
        IntPtr p = Marshal.AllocHGlobal(size);
        try {
            int ret;
            int st = NtQuerySystemInformation(SystemMemoryListInformation, p, size, out ret);
            if (st != 0 && ret > size) {
                Marshal.FreeHGlobal(p);
                size = ret;
                p = Marshal.AllocHGlobal(size);
                st = NtQuerySystemInformation(SystemMemoryListInformation, p, size, out ret);
            }
            if (st != 0) return null;
            long[] v = new long[count];
            for (int i = 0; i < count; i++) v[i] = Marshal.ReadIntPtr(p, i * IntPtr.Size).ToInt64();
            return v;
        } finally { Marshal.FreeHGlobal(p); }
    }
}

public static class SXColor {
    // { matiz 0-359, saturacao 0-100, brilho 0-100, achou cor (1) ou imagem neutra (0) }
    public static int[] Analyze(string path) {
        const int W = 192, H = 108;
        using (Image src = Image.FromFile(path))
        using (Bitmap bmp = new Bitmap(W, H, PixelFormat.Format32bppArgb)) {
            using (Graphics g = Graphics.FromImage(bmp)) {
                g.InterpolationMode = System.Drawing.Drawing2D.InterpolationMode.HighQualityBilinear;
                g.DrawImage(src, 0, 0, W, H);
            }
            BitmapData data = bmp.LockBits(new Rectangle(0, 0, W, H), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
            int stride = data.Stride;
            byte[] px = new byte[stride * H];
            Marshal.Copy(data.Scan0, px, 0, px.Length);
            bmp.UnlockBits(data);
            double sx = 0, sy = 0, ss = 0, sv = 0, sw = 0;
            for (int y = 0; y < H; y++) {
                for (int x = 0; x < W; x++) {
                    int i = y * stride + x * 4;
                    double b = px[i] / 255.0, gr = px[i + 1] / 255.0, r = px[i + 2] / 255.0;
                    double max = Math.Max(r, Math.Max(gr, b)), min = Math.Min(r, Math.Min(gr, b));
                    double d = max - min;
                    if (max < 0.08 || d <= 0) continue;
                    double s = d / max;
                    if (s < 0.12) continue;
                    double h;
                    if (max == r) h = 60.0 * (((gr - b) / d) % 6.0);
                    else if (max == gr) h = 60.0 * (((b - r) / d) + 2.0);
                    else h = 60.0 * (((r - gr) / d) + 4.0);
                    if (h < 0) h += 360.0;
                    double w = s * s * max;
                    double rad = h * Math.PI / 180.0;
                    sx += Math.Cos(rad) * w;
                    sy += Math.Sin(rad) * w;
                    ss += s * w;
                    sv += max * w;
                    sw += w;
                }
            }
            if (sw < 0.5) return new int[] { 0, 0, 0, 0 };
            double hue = Math.Atan2(sy, sx) * 180.0 / Math.PI;
            if (hue < 0) hue += 360.0;
            return new int[] { ((int)Math.Round(hue)) % 360, (int)Math.Round(100 * ss / sw), (int)Math.Round(100 * sv / sw), 1 };
        }
    }
    static byte Clamp(double v) { int i = (int)Math.Round(v); return (byte)(i < 0 ? 0 : (i > 255 ? 255 : i)); }

    static void Finish(byte[] px, int i, double r, double g, double b, double m, double n) {
        px[i] = Clamp(b * m + n);
        px[i + 1] = Clamp(g * m + n);
        px[i + 2] = Clamp(r * m + n);
        px[i + 3] = 255;
    }
    static double Vignette(int x, int y, int W, int H) {
        double vx = (x - W * 0.5) / (W * 0.75), vy = (y - H * 0.5) / (H * 0.75);
        double vs = Math.Min(1.0, Math.Max(0.0, (Math.Sqrt(vx * vx + vy * vy) - 0.45) / 0.7));
        return 1 - 0.6 * vs * vs * (3 - 2 * vs);
    }

    // fundo do wallpaper por pixel em ponto flutuante: gradiente grafite, brilho na cor escolhida, nucleo opcional,
    // vinheta e dither triangular (sem as faixas que o GDI+ gera em gradientes escuros)
    public static void PaintBackground(Bitmap bmp, double gx, double gy, double gr, int seed, int[] glow, int[] core, double coreSize) {
        int W = bmp.Width, H = bmp.Height;
        BitmapData data = bmp.LockBits(new Rectangle(0, 0, W, H), ImageLockMode.WriteOnly, PixelFormat.Format32bppArgb);
        int stride = data.Stride;
        byte[] px = new byte[stride * H];
        Random rnd = new Random(seed);
        double ang = 35.0 * Math.PI / 180.0, ca = Math.Cos(ang), sa = Math.Sin(ang);
        double span = W * ca + H * sa;
        double coreR = H * coreSize;
        for (int y = 0; y < H; y++) {
            for (int x = 0; x < W; x++) {
                double t = (x * ca + y * sa) / span;
                double r = 17 - 12 * t, g = 18 - 12 * t, b = 21 - 14 * t;
                double dx = x - gx, dy = y - gy, d2 = dx * dx + dy * dy;
                double f = Math.Exp(-2.6 * d2 / (gr * gr)) * 0.22;
                r += (glow[0] - r) * f; g += (glow[1] - g) * f; b += (glow[2] - b) * f;
                if (coreR > 0) {
                    double fc = Math.Exp(-2.4 * d2 / (coreR * coreR)) * 0.42;
                    r += (core[0] - r) * fc; g += (core[1] - g) * fc; b += (core[2] - b) * fc;
                }
                Finish(px, y * stride + x * 4, r, g, b, Vignette(x, y, W, H), rnd.NextDouble() - rnd.NextDouble());
            }
        }
        Marshal.Copy(px, 0, data.Scan0, px.Length);
        bmp.UnlockBits(data);
    }

    // aurora: duas faixas de luz suaves e onduladas sobre o grafite
    public static void PaintAurora(Bitmap bmp, int seed, int[] c1, int[] c2) {
        int W = bmp.Width, H = bmp.Height;
        BitmapData data = bmp.LockBits(new Rectangle(0, 0, W, H), ImageLockMode.WriteOnly, PixelFormat.Format32bppArgb);
        int stride = data.Stride;
        byte[] px = new byte[stride * H];
        Random rnd = new Random(seed);
        double ang = 35.0 * Math.PI / 180.0, ca = Math.Cos(ang), sa = Math.Sin(ang);
        double span = W * ca + H * sa;
        for (int y = 0; y < H; y++) {
            for (int x = 0; x < W; x++) {
                double t = (x * ca + y * sa) / span;
                double r = 16 - 11 * t, g = 17 - 11 * t, b = 20 - 13 * t;
                double fx = x / (double)W;
                double y1 = H * (0.60 + 0.08 * Math.Sin(fx * Math.PI * 1.8 + 0.6));
                double d1 = (y - y1) / (H * 0.11);
                double a1 = Math.Exp(-d1 * d1) * (0.30 + 0.16 * Math.Sin(fx * Math.PI * 1.3 + 1.1));
                double y2 = H * (0.50 + 0.06 * Math.Sin(fx * Math.PI * 2.6 + 2.2));
                double d2 = (y - y2) / (H * 0.05);
                double a2 = Math.Exp(-d2 * d2) * (0.16 + 0.08 * Math.Sin(fx * Math.PI * 2.0 + 0.3));
                if (a1 < 0) a1 = 0;
                if (a2 < 0) a2 = 0;
                r += (c1[0] - r) * a1; g += (c1[1] - g) * a1; b += (c1[2] - b) * a1;
                r += (c2[0] - r) * a2; g += (c2[1] - g) * a2; b += (c2[2] - b) * a2;
                Finish(px, y * stride + x * 4, r, g, b, Vignette(x, y, W, H), rnd.NextDouble() - rnd.NextDouble());
            }
        }
        Marshal.Copy(px, 0, data.Scan0, px.Length);
        bmp.UnlockBits(data);
    }

    public static int[] HsvToRgb(double h, double s, double v) {
        h = ((h % 360.0) + 360.0) % 360.0;
        double c = v * s, hp = h / 60.0, x = c * (1 - Math.Abs(hp % 2 - 1)), m = v - c;
        double r = 0, g = 0, b = 0;
        if (hp < 1) { r = c; g = x; }
        else if (hp < 2) { r = x; g = c; }
        else if (hp < 3) { g = c; b = x; }
        else if (hp < 4) { g = x; b = c; }
        else if (hp < 5) { r = x; b = c; }
        else { r = c; b = x; }
        return new int[] { (int)Math.Round((r + m) * 255), (int)Math.Round((g + m) * 255), (int)Math.Round((b + m) * 255) };
    }
}
'@
if (-not ('SXNative' -as [type])) { Add-Type -TypeDefinition $NativeSrc -ReferencedAssemblies System.Drawing }

# =============================== COMPARTILHADO (interface + worker) ===============================
# Catalogo e utilitarios usados nos dois lados. O worker recria tudo a partir do texto deste bloco,
# entao nada aqui pode depender de variaveis da interface.
$SharedScript = {
    function T([string]$pt, [string]$en) { if ($SXLang -eq 'en') { return $en } return $pt }
    function Get-Tx($v) {
        if ($null -eq $v) { return '' }
        if ($v -is [array]) { if ($SXLang -eq 'en' -and $v.Count -gt 1) { return [string]$v[1] } return [string]$v[0] }
        return [string]$v
    }
    function Set-RegRaw([string]$Path, [string]$Name, $Value, [string]$Type = 'DWord') {
        if (-not (Test-Path -LiteralPath $Path)) { New-Item -Path $Path -Force | Out-Null }
        New-ItemProperty -LiteralPath $Path -Name $Name -Value $Value -PropertyType $Type -Force | Out-Null
    }
    function Get-RegValue([string]$Path, [string]$Name) {
        $k = Get-Item -LiteralPath $Path -ErrorAction SilentlyContinue
        if (-not $k) { return $null }
        $rn = if ($Name -eq '(default)') { '' } else { $Name }
        if (-not ($k.GetValueNames() -contains $rn)) { return $null }
        return $k.GetValue($rn, $null, 'DoNotExpandEnvironmentNames')
    }
    function Format-Size([double]$Bytes) {
        if ($Bytes -lt 0) { return '?' }
        if ([Math]::Abs($Bytes) -ge 1GB) { return ('{0:N2} GB' -f ($Bytes / 1GB)) }
        if ([Math]::Abs($Bytes) -ge 1MB) { return ('{0:N0} MB' -f ($Bytes / 1MB)) }
        return ('{0:N0} KB' -f ($Bytes / 1KB))
    }

    $SXAdv = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
    $SXPersonalize = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'
    $SXClassicMenu = 'HKCU:\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}'

    $SXSections = @{
        'perf.power'   = 'Energia e CPU', 'Power and CPU'
        'perf.gpu'     = 'GPU e jogos', 'GPU and games'
        'perf.mem'     = 'Memória', 'Memory'
        'perf.disk'    = 'Disco', 'Disk'
        'perf.sec'     = 'Segurança x desempenho', 'Security vs performance'
        'priv.tele'    = 'Telemetria do Windows', 'Windows telemetry'
        'priv.ads'     = 'Anúncios, IA e Widgets', 'Ads, AI and Widgets'
        'priv.search'  = 'Pesquisa', 'Search'
        'priv.perm'    = 'Permissões e segundo plano', 'Permissions and background'
        'priv.apps'    = 'Telemetria de apps e navegadores', 'App and browser telemetry'
        'priv.svc'     = 'Serviços', 'Services'
        'ui.start'     = 'Menu Iniciar', 'Start menu'
        'ui.taskbar'   = 'Barra de tarefas', 'Taskbar'
        'ui.explorer'  = 'Explorador de Arquivos', 'File Explorer'
        'ui.notif'     = 'Notificações', 'Notifications'
        'ui.fx'        = 'Efeitos visuais', 'Visual effects'
        'ui.wu'        = 'Windows Update', 'Windows Update'
        'net.net'      = 'Conexão', 'Connection'
        'net.dns'      = 'DNS', 'DNS'
        'net.input'    = 'Mouse e teclado', 'Mouse and keyboard'
        'theme.win'    = 'Aparência do Windows', 'Windows appearance'
    }

    # Level: 1 = Seguro (entra nos 3 modos), 2 = Balanceado, 3 = Completo, 0 = opcional (nunca entra sozinho)
    # Reg: 'caminho|nome|valor|tipo' (tipo padrao DWord). Svc: servicos a desativar. Tasks: 'pasta|nome' (pasta * = qualquer).
    # Apply/Test: logica propria. Test devolve $true/$false, 'on'/'off'/'na' ou $null (desconhecido).
    function Get-SXCatalog([int]$RamGB = 16) {
        function New-SXItem([hashtable]$T) {
            $regs = @(foreach ($s in @($T.Reg)) {
                if (-not $s) { continue }
                $p = ([string]$s) -split '\|', 4
                $type = if ($p.Count -ge 4 -and $p[3]) { $p[3] } else { 'DWord' }
                $val = $p[2]
                if ($type -eq 'DWord') { $n = [int64]$val; if ($n -gt [int32]::MaxValue) { $n -= 4294967296 }; $val = [int32]$n }
                @{ Path = $p[0]; Name = $p[1]; Value = $val; Type = $type }
            })
            [pscustomobject]@{
                Id = $T.Id; Tab = $T.Tab; Sec = $T.Sec; Title = $T.Title; Desc = $T.Desc; Info = $T.Info
                Level = [int]$T.Level; Badges = @($T.Badges | Where-Object { $_ }); Live = [bool]$T.Live
                Choices = $T.Choices; Need = [string]$T.Need; Tail = [bool]$T.Tail; Reboot = [bool]$T.Reboot; Explorer = [bool]$T.Explorer
                RegList = $regs; Svc = @($T.Svc | Where-Object { $_ }); Tasks = @($T.Tasks | Where-Object { $_ })
                Apply = $T.Apply; Test = $T.Test; LiveGet = $T.LiveGet; LiveSet = $T.LiveSet
            }
        }
        $mm = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management'
        $sp = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile'
        $edge = 'HKLM:\SOFTWARE\Policies\Microsoft\Edge'
        $cdm = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'
        $wsp = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Search'
        $ofc = 'HKCU:\Software\Policies\Microsoft\Office'

        @(
        # =============================== DESEMPENHO ===============================
        New-SXItem @{ Id = 'PowerPlan'; Tab = 'Perf'; Sec = 'perf.power'; Level = 1
            Title = 'Energia no máximo', 'Maximum power'
            Desc  = 'Plano Alto desempenho, sem estacionamento de núcleos, PC nunca suspende e hibernação desligada.', 'High performance plan, no core parking, PC never sleeps and hibernation off.'
            Info  = 'CPMINCORES = 100, PCIe e USB sem economia de energia, suspensão e disco em Nunca, tela no tempo escolhido, hibernação e Inicialização rápida desligadas. Em notebook, muda só os valores na tomada. Em Ryzen X3D com 2 CCDs (7900X3D, 7950X3D, 9900X3D, 9950X3D), mantém o plano Equilibrado.', 'CPMINCORES = 100, PCIe and USB without power saving, sleep and disk set to Never, screen timeout as chosen, hibernation and Fast Startup off. On laptops, only plugged-in values change. On dual-CCD Ryzen X3D (7900X3D, 7950X3D, 9900X3D, 9950X3D), the Balanced plan is kept.'
            Choices = @(
                @{ Label = 'Tela: nunca', 'Screen: never'; Value = 0; Default = $true }
                @{ Label = 'Tela: 10 min', 'Screen: 10 min'; Value = 10 }
                @{ Label = 'Tela: 30 min', 'Screen: 30 min'; Value = 30 }
            )
            Apply = {
                $ErrorActionPreference = 'Continue'
                $cpu = [string](Get-CimInstance -ClassName Win32_Processor | Select-Object -First 1).Name
                $dual = $cpu -match '(7900|7950|9900|9950)X3D'
                $laptop = [bool](Get-CimInstance -ClassName Win32_Battery -ErrorAction SilentlyContinue)
                $hp = '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c'
                $cur = [regex]::Match((& powercfg.exe /getactivescheme | Out-String), $GuidRx).Value
                $hib = (Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\Power' -ErrorAction SilentlyContinue).HibernateEnabled -eq 1
                if ($cur) { Add-Undo 'power' @{ T = 'power'; Scheme = $cur; Hibernate = $hib; Monitor = (Get-PowerAc 'SUB_VIDEO' 'VIDEOIDLE'); Sleep = (Get-PowerAc 'SUB_SLEEP' 'STANDBYIDLE') } }
                if ($dual) { Log (T 'Ryzen X3D com 2 CCDs: mantendo o plano Equilibrado e o estacionamento de núcleos (o driver da AMD usa isso nos jogos).' 'Dual-CCD Ryzen X3D: keeping Balanced and core parking (the AMD driver relies on it in games).') 'WARN' }
                elseif ($laptop) { Log (T 'Notebook: mantendo o plano atual e ajustando só os valores na tomada.' 'Laptop: keeping the current plan and changing only plugged-in values.') }
                else {
                    # algumas instalacoes nao listam o Alto desempenho: recria a partir do modelo do Windows
                    if ((& powercfg.exe /list | Out-String) -notmatch $hp) { & powercfg.exe -duplicatescheme $hp $hp 2>&1 | Out-Null }
                    & powercfg.exe /setactive $hp 2>&1 | Out-Null
                    $now = [regex]::Match((& powercfg.exe /getactivescheme | Out-String), $GuidRx).Value
                    if ($now -eq $hp) { Log (T 'Plano Alto desempenho ativo' 'High performance plan active') 'OK' }
                    else { Log (T 'Este PC não aceita o plano Alto desempenho (Modern Standby): os ajustes vão para o plano atual.' 'This PC does not allow the High performance plan (Modern Standby): settings go to the current plan.') 'WARN' }
                    & powercfg.exe /setacvalueindex scheme_current sub_processor CPMINCORES 100 2>&1 | Out-Null
                }
                $mon = [int]$Choice
                & powercfg.exe /change monitor-timeout-ac $mon 2>&1 | Out-Null
                & powercfg.exe /change standby-timeout-ac 0 2>&1 | Out-Null
                & powercfg.exe /change hibernate-timeout-ac 0 2>&1 | Out-Null
                & powercfg.exe /change disk-timeout-ac 0 2>&1 | Out-Null
                & powercfg.exe /setacvalueindex scheme_current 2a737441-1930-4402-8d77-b2bebba308a3 48e6b7a6-50f5-4782-a5d4-53bb8f07e226 0 2>&1 | Out-Null
                & powercfg.exe /setacvalueindex scheme_current sub_pciexpress ee12f906-d277-404b-b6da-e5fa1a576df5 0 2>&1 | Out-Null
                & powercfg.exe /setactive scheme_current 2>&1 | Out-Null
                & powercfg.exe /hibernate off 2>&1 | Out-Null
                $txt = if ($mon -eq 0) { T 'nunca' 'never' } else { "$mon min" }
                Log ((T 'Tela desliga: {0} | suspensão: nunca | hibernação: desligada | USB e PCIe sem economia' 'Screen off: {0} | sleep: never | hibernation: off | USB and PCIe without power saving') -f $txt) 'OK'
            }
            Test = {
                $okMon = (Get-PowerAc 'SUB_VIDEO' 'VIDEOIDLE') -eq ([int]$Choice * 60)
                $okSleep = (Get-PowerAc 'SUB_SLEEP' 'STANDBYIDLE') -eq 0
                $hibOff = (Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\Power' -ErrorAction SilentlyContinue).HibernateEnabled -ne 1
                $cpu = [string](Get-CimInstance -ClassName Win32_Processor | Select-Object -First 1).Name
                $skipPlan = ($cpu -match '(7900|7950|9900|9950)X3D') -or [bool](Get-CimInstance -ClassName Win32_Battery -ErrorAction SilentlyContinue)
                $okPlan = $skipPlan -or ([regex]::Match((& powercfg.exe /getactivescheme | Out-String), $GuidRx).Value -eq '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c')
                return ($okMon -and $okSleep -and $hibOff -and $okPlan)
            } }
        New-SXItem @{ Id = 'PowerThrottling'; Tab = 'Perf'; Sec = 'perf.power'; Level = 1; Badges = 'REINICIAR'; Reboot = $true
            Title = 'Sem Power Throttling', 'No Power Throttling'
            Desc  = 'Apps em segundo plano rodam sem limite de CPU imposto pelo Windows.', 'Background apps run without Windows CPU limits.'
            Info  = 'PowerThrottlingOff = 1.', 'PowerThrottlingOff = 1.'
            Reg   = 'HKLM:\SYSTEM\CurrentControlSet\Control\Power\PowerThrottling|PowerThrottlingOff|1' }
        New-SXItem @{ Id = 'ForegroundBoost'; Tab = 'Perf'; Sec = 'perf.power'; Level = 2
            Title = 'Prioridade do app em primeiro plano', 'Foreground app priority'
            Desc  = 'Win32PrioritySeparation: quanto tempo de CPU o app em foco recebe em relação aos apps em segundo plano.', 'Win32PrioritySeparation: how much CPU time the focused app gets compared to background apps.'
            Info  = '26 hex (38): intervalos curtos e variáveis, app em foco com fatia de tempo 3x maior. 28 hex (40): intervalos curtos e fixos, sem reforço. 24 hex (36): intervalos curtos e variáveis, sem reforço. Padrão (2): valor original do Windows.', '26 hex (38): short, variable intervals, focused app gets a 3x longer time slice. 28 hex (40): short, fixed intervals, no boost. 24 hex (36): short, variable intervals, no boost. Default (2): original Windows value.'
            Choices = @(
                @{ Label = '26 hex (38)', '26 hex (38)'; Value = 38; Default = $true }
                @{ Label = '28 hex (40)', '28 hex (40)'; Value = 40 }
                @{ Label = '24 hex (36)', '24 hex (36)'; Value = 36 }
                @{ Label = 'Padrão (2)', 'Default (2)'; Value = 2 }
            )
            Apply = {
                Set-Reg 'HKLM:\SYSTEM\CurrentControlSet\Control\PriorityControl' 'Win32PrioritySeparation' ([int]$Choice)
                Log ('Win32PrioritySeparation = 0x{0:X}' -f [int]$Choice) 'OK'
            }
            Test = { (Get-RegValue 'HKLM:\SYSTEM\CurrentControlSet\Control\PriorityControl' 'Win32PrioritySeparation') -eq [int]$Choice } }
        New-SXItem @{ Id = 'Hags'; Tab = 'Perf'; Sec = 'perf.gpu'; Level = 1; Badges = 'REINICIAR'; Reboot = $true
            Title = 'Agendamento de GPU por hardware', 'Hardware-accelerated GPU scheduling'
            Desc  = 'Liga o HAGS. Necessário para o Frame Generation (DLSS 3/4).', 'Turns on HAGS. Required for Frame Generation (DLSS 3/4).'
            Info  = 'HwSchMode = 2.', 'HwSchMode = 2.'
            Reg   = 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers|HwSchMode|2' }
        New-SXItem @{ Id = 'GameMode'; Tab = 'Perf'; Sec = 'perf.gpu'; Level = 1
            Title = 'Modo de Jogo ligado', 'Game Mode on'
            Desc  = 'Liga o Modo de Jogo: o jogo ganha prioridade e o Windows Update não instala durante a partida.', 'Turns on Game Mode: the game gets priority and Windows Update does not install mid-game.'
            Info  = 'AutoGameModeEnabled = 1 e AllowAutoGameMode = 1.', 'AutoGameModeEnabled = 1 and AllowAutoGameMode = 1.'
            Reg   = 'HKCU:\Software\Microsoft\GameBar|AutoGameModeEnabled|1', 'HKCU:\Software\Microsoft\GameBar|AllowAutoGameMode|1' }
        New-SXItem @{ Id = 'GameBarOff'; Tab = 'Perf'; Sec = 'perf.gpu'; Level = 1
            Title = 'Game Bar e gravação em segundo plano desligadas', 'Game Bar and background recording off'
            Desc  = 'Desliga a gravação em segundo plano, a abertura pelo botão Xbox do controle e o painel inicial da Game Bar.', 'Turns off background recording, opening from the controller Xbox button and the Game Bar startup panel.'
            Info  = 'GameDVR_Enabled = 0, AppCaptureEnabled = 0, política AllowGameDVR = 0, UseNexusForGameBarEnabled = 0 e ShowStartupPanel = 0. Os serviços do Xbox continuam ativos.', 'GameDVR_Enabled = 0, AppCaptureEnabled = 0, AllowGameDVR policy = 0, UseNexusForGameBarEnabled = 0 and ShowStartupPanel = 0. Xbox services stay on.'
            Reg   = 'HKCU:\System\GameConfigStore|GameDVR_Enabled|0', 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR|AppCaptureEnabled|0',
                    'HKLM:\SOFTWARE\Policies\Microsoft\Windows\GameDVR|AllowGameDVR|0', 'HKCU:\Software\Microsoft\GameBar|UseNexusForGameBarEnabled|0',
                    'HKCU:\Software\Microsoft\GameBar|ShowStartupPanel|0' }
        New-SXItem @{ Id = 'WindowedGames'; Tab = 'Perf'; Sec = 'perf.gpu'; Level = 1
            Title = 'Otimizações para jogos em janela', 'Optimizations for windowed games'
            Desc  = 'Jogos DX10/DX11 em janela sem borda usam flip model: menos latência e suporte a VRR.', 'DX10/DX11 borderless games use flip model: lower latency and VRR support.'
            Info  = 'SwapEffectUpgradeEnable = 1 em DirectXUserGlobalSettings (Configurações > Tela > Gráficos).', 'SwapEffectUpgradeEnable = 1 in DirectXUserGlobalSettings (Settings > Display > Graphics).'
            Apply = {
                $k = 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'
                $cur = Get-RegValue $k 'DirectXUserGlobalSettings'
                $parts = [ordered]@{}
                foreach ($p in ("$cur" -split ';')) { if ($p -match '^\s*([^=]+?)\s*=\s*(.*?)\s*$') { $parts[$matches[1]] = $matches[2] } }
                $parts['SwapEffectUpgradeEnable'] = '1'
                $val = (($parts.Keys | ForEach-Object { '{0}={1}' -f $_, $parts[$_] }) -join ';') + ';'
                Set-Reg $k 'DirectXUserGlobalSettings' $val 'String'
                Log ((T 'Otimizações para jogos em janela ligadas ({0})' 'Windowed game optimizations on ({0})') -f $val) 'OK'
            }
            Test = { "$(Get-RegValue 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences' 'DirectXUserGlobalSettings')" -match 'SwapEffectUpgradeEnable=1' } }
        New-SXItem @{ Id = 'Pagefile'; Tab = 'Perf'; Sec = 'perf.mem'; Level = 1; Badges = 'REINICIAR'; Reboot = $true
            Title = 'Pagefile para jogos pesados', 'Pagefile for heavy games'
            Desc  = 'Pagefile grande e fixo no disco do sistema, para jogos pesados e compilação de shaders.', 'Large fixed pagefile on the system drive, for heavy games and shader compilation.'
            Info  = 'Tamanho escolhido como inicial e 1,5x como máximo. Auto: 32 GB com até 16 GB de RAM, 24 GB com até 32 GB e 16 GB acima disso. Se faltar espaço, usa o maior tamanho que couber deixando 15 GB livres.', 'Chosen size as initial and 1.5x as maximum. Auto: 32 GB with up to 16 GB of RAM, 24 GB up to 32 GB and 16 GB above that. If space is short, it uses the largest size that fits while leaving 15 GB free.'
            Choices = @(
                @{ Label = 'Auto', 'Auto'; Value = 0; Default = $true }
                @{ Label = '16 GB', '16 GB'; Value = 16 }
                @{ Label = '24 GB', '24 GB'; Value = 24 }
                @{ Label = '32 GB', '32 GB'; Value = 32 }
                @{ Label = '48 GB', '48 GB'; Value = 48 }
            )
            Apply = {
                $sys = $env:SystemDrive
                $want = if ([int]$Choice -gt 0) { [int]$Choice } else { Get-AutoPagefileGB }
                $cs = Get-CimInstance -ClassName Win32_ComputerSystem
                $all = @(Get-CimInstance -ClassName Win32_PageFileSetting -ErrorAction SilentlyContinue)
                $pf = $all | Where-Object { $_.Name -like "$sys\*" } | Select-Object -First 1
                $curFile = Get-Item -LiteralPath "$sys\pagefile.sys" -Force -ErrorAction SilentlyContinue
                $free = [double](Get-PSDrive -Name $sys.TrimEnd(':')).Free + $(if ($curFile) { [double]$curFile.Length } else { 0 })
                $size = $want
                while ($size -gt 8 -and $free -lt ($size + 15) * 1GB) { $size -= 8 }
                if ($free -lt ($size + 15) * 1GB) { Log ((T 'Pouco espaço livre no {0} ({1:N0} GB): pagefile não alterado.' 'Low free space on {0} ({1:N0} GB): pagefile unchanged.') -f $sys, ($free / 1GB)) 'WARN'; return }
                if ($size -lt $want) { Log ((T 'Espaço curto no {0}: usando {1} GB em vez de {2} GB.' 'Low space on {0}: using {1} GB instead of {2} GB.') -f $sys, $size, $want) 'WARN' }
                $init = $size * 1024
                $max = [int][Math]::Round($size * 1.5) * 1024
                Add-Undo 'pagefile' @{ T = 'pagefile'; Auto = [bool]$cs.AutomaticManagedPagefile
                    Files = @($all | ForEach-Object { @{ Name = $_.Name; Initial = [int]$_.InitialSize; Max = [int]$_.MaximumSize } }) }
                if ($cs.AutomaticManagedPagefile) { Set-CimInstance -InputObject $cs -Property @{ AutomaticManagedPagefile = $false } }
                if (-not $pf) {
                    New-CimInstance -ClassName Win32_PageFileSetting -Property @{ Name = "$sys\pagefile.sys" } | Out-Null
                    $pf = Get-CimInstance -ClassName Win32_PageFileSetting | Where-Object { $_.Name -like "$sys\*" } | Select-Object -First 1
                }
                Set-CimInstance -InputObject $pf -Property @{ InitialSize = [uint32]$init; MaximumSize = [uint32]$max }
                Log ((T 'Pagefile no {0}: {1} GB inicial, até {2} GB' 'Pagefile on {0}: {1} GB initial, up to {2} GB') -f $sys, $size, ($max / 1024)) 'OK'
            }
            Test = {
                $want = if ([int]$Choice -gt 0) { [int]$Choice } else { Get-AutoPagefileGB }
                $cs = Get-CimInstance -ClassName Win32_ComputerSystem
                if ($cs.AutomaticManagedPagefile) { return $false }
                $pf = Get-CimInstance -ClassName Win32_PageFileSetting -ErrorAction SilentlyContinue | Where-Object { $_.Name -like "$env:SystemDrive\*" } | Select-Object -First 1
                return ($pf -and $pf.InitialSize -ge ($want - 8) * 1024 -and $pf.InitialSize -le $want * 1024)
            } }
        New-SXItem @{ Id = 'SysMain'; Tab = 'Perf'; Sec = 'perf.mem'; Level = 2
            Title = 'Superfetch (SysMain) e Prefetch desligados', 'Superfetch (SysMain) and Prefetch off'
            Desc  = 'Desativa o SysMain (Superfetch) e o Prefetch.', 'Disables SysMain (Superfetch) and Prefetch.'
            Info  = 'Serviço SysMain desativado, EnablePrefetcher = 0 e EnableSuperfetch = 0.', 'SysMain service disabled, EnablePrefetcher = 0 and EnableSuperfetch = 0.'
            Svc   = 'SysMain'
            Reg   = "$mm\PrefetchParameters|EnablePrefetcher|0", "$mm\PrefetchParameters|EnableSuperfetch|0" }
        New-SXItem @{ Id = 'MemCompression'; Tab = 'Perf'; Sec = 'perf.mem'; Level = $(if ($RamGB -ge 32) { 3 } else { 0 }); Badges = 'REINICIAR'; Reboot = $true
            Title = 'Desligar compressão de memória', 'Disable memory compression'
            Desc  = 'Desliga a compressão de memória do Windows.', 'Turns off Windows memory compression.'
            Info  = 'Disable-MMAgent -MemoryCompression. Entra no modo Completo só com 32 GB de RAM ou mais.', 'Disable-MMAgent -MemoryCompression. Only part of the Full mode with 32 GB of RAM or more.'
            Apply = {
                Invoke-WithSysMain {
                    if (-not (Get-MMAgent).MemoryCompression) { Log (T 'Compressão de memória já estava desligada' 'Memory compression was already off') 'OK'; return }
                    Add-Undo 'mmagent' @{ T = 'mmagent' }
                    Disable-MMAgent -MemoryCompression
                    Log (T 'Compressão de memória desligada' 'Memory compression disabled') 'OK'
                }
            }
            Test = { -not (Get-Process -Name 'Memory Compression' -ErrorAction SilentlyContinue) } }
        New-SXItem @{ Id = 'OptimizeDrive'; Tab = 'Perf'; Sec = 'perf.disk'; Level = 3; Tail = $true
            Title = 'Otimizar a unidade do sistema', 'Optimize the system drive'
            Desc  = 'TRIM no SSD ou desfragmentação no HD.', 'TRIM on SSDs or defrag on HDDs.'
            Info  = 'defrag /O na unidade do sistema, o mesmo de "Desfragmentar e Otimizar Unidades". Roda no fim.', 'defrag /O on the system drive, same as "Defragment and Optimize Drives". Runs at the end.'
            Apply = {
                $c = Invoke-Logged 'defrag.exe' "$($env:SystemDrive) /O /U /V" 'Defrag'
                if ($c -eq 0) { Log (T 'Unidade otimizada' 'Drive optimized') 'OK' } else { Log ('defrag: {0}' -f $c) 'WARN' }
            } }
        New-SXItem @{ Id = 'Vbs'; Tab = 'Perf'; Sec = 'perf.sec'; Level = 3; Badges = 'REINICIAR'; Reboot = $true
            Title = 'Isolamento de núcleo desligado', 'Core isolation off'
            Desc  = 'Desliga VBS, Integridade de Memória e a pilha imposta por hardware no kernel.', 'Turns off VBS, Memory Integrity and kernel hardware-enforced stack protection.'
            Info  = 'EnableVirtualizationBasedSecurity = 0, HVCI Enabled = 0 e KernelShadowStacks Enabled = 0. Para religar: Segurança do Windows > Segurança do dispositivo > Isolamento de núcleo, ou Ferramentas > Desfazer ajustes.', 'EnableVirtualizationBasedSecurity = 0, HVCI Enabled = 0 and KernelShadowStacks Enabled = 0. To turn it back on: Windows Security > Device security > Core isolation, or Tools > Undo changes.'
            Reg   = 'HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard|EnableVirtualizationBasedSecurity|0',
                    'HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity|Enabled|0',
                    'HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\KernelShadowStacks|Enabled|0' }

        # =============================== PRIVACIDADE ===============================
        New-SXItem @{ Id = 'Telemetry'; Tab = 'Privacy'; Sec = 'priv.tele'; Level = 1
            Title = 'Telemetria no mínimo', 'Minimum telemetry'
            Desc  = 'Telemetria no nível mínimo, sem histórico de atividades e sem ID de anúncios.', 'Telemetry at the minimum level, no activity history and no advertising ID.'
            Info  = 'AllowTelemetry = 0, logs e dumps de diagnóstico limitados, histórico de atividades, experiências personalizadas, pedidos de feedback e ID de anúncios desligados.', 'AllowTelemetry = 0, limited diagnostic logs and dumps, activity history, tailored experiences, feedback requests and advertising ID off.'
            Reg   = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection|AllowTelemetry|0', 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection|DoNotShowFeedbackNotifications|1',
                    'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection|LimitDiagnosticLogCollection|1', 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection|LimitDumpCollection|1',
                    'HKLM:\SOFTWARE\Policies\Microsoft\Windows\AdvertisingInfo|DisabledByGroupPolicy|1', 'HKCU:\Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo|Enabled|0',
                    'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System|EnableActivityFeed|0', 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System|PublishUserActivities|0',
                    'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System|UploadUserActivities|0', 'HKCU:\Software\Policies\Microsoft\Windows\CloudContent|DisableTailoredExperiencesWithDiagnosticData|1',
                    'HKCU:\Software\Microsoft\Windows\CurrentVersion\Privacy|TailoredExperiencesWithDiagnosticDataEnabled|0', 'HKCU:\Software\Microsoft\Siuf\Rules|NumberOfSIUFInPeriod|0' }
        New-SXItem @{ Id = 'TelemetryTasks'; Tab = 'Privacy'; Sec = 'priv.tele'; Level = 1
            Title = 'Tarefas agendadas de telemetria', 'Telemetry scheduled tasks'
            Desc  = 'Desativa as tarefas agendadas que coletam e enviam dados de uso.', 'Disables the scheduled tasks that collect and send usage data.'
            Info  = 'Compatibility Appraiser, ProgramDataUpdater, MareBackup, PcaPatchDbTask, Autochk Proxy, CEIP (Consolidator, UsbCeip, KernelCeipTask), DiskDiagnosticDataCollector, Feedback (DmClient), Device Information, Sqm-Tasks, GatherNetworkInfo, WinSAT, CreateObjectTask e a fila do Relatório de Erros.', 'Compatibility Appraiser, ProgramDataUpdater, MareBackup, PcaPatchDbTask, Autochk Proxy, CEIP (Consolidator, UsbCeip, KernelCeipTask), DiskDiagnosticDataCollector, Feedback (DmClient), Device Information, Sqm-Tasks, GatherNetworkInfo, WinSAT, CreateObjectTask and the Error Reporting queue.'
            Tasks = '\Microsoft\Windows\Application Experience\|Microsoft Compatibility Appraiser', '\Microsoft\Windows\Application Experience\|Microsoft Compatibility Appraiser Exp',
                    '\Microsoft\Windows\Application Experience\|ProgramDataUpdater', '\Microsoft\Windows\Application Experience\|MareBackup',
                    '\Microsoft\Windows\Application Experience\|PcaPatchDbTask', '\Microsoft\Windows\Autochk\|Proxy',
                    '\Microsoft\Windows\Customer Experience Improvement Program\|Consolidator', '\Microsoft\Windows\Customer Experience Improvement Program\|UsbCeip',
                    '\Microsoft\Windows\Customer Experience Improvement Program\|KernelCeipTask', '\Microsoft\Windows\DiskDiagnostic\|Microsoft-Windows-DiskDiagnosticDataCollector',
                    '\Microsoft\Windows\Feedback\Siuf\|DmClient', '\Microsoft\Windows\Feedback\Siuf\|DmClientOnScenarioDownload',
                    '\Microsoft\Windows\Device Information\|Device', '\Microsoft\Windows\Device Information\|Device User',
                    '\Microsoft\Windows\PI\|Sqm-Tasks', '\Microsoft\Windows\NetTrace\|GatherNetworkInfo',
                    '\Microsoft\Windows\Maintenance\|WinSAT', '\Microsoft\Windows\CloudExperienceHost\|CreateObjectTask',
                    '\Microsoft\Windows\Windows Error Reporting\|QueueReporting' }
        New-SXItem @{ Id = 'SvcTelemetry'; Tab = 'Privacy'; Sec = 'priv.tele'; Level = 1
            Title = 'Serviços de telemetria', 'Telemetry services'
            Desc  = 'Desativa os serviços DiagTrack e WAP Push.', 'Disables the DiagTrack and WAP Push services.'
            Info  = 'Para e desativa DiagTrack (Experiências do Usuário Conectado e Telemetria) e dmwappushservice.', 'Stops and disables DiagTrack (Connected User Experiences and Telemetry) and dmwappushservice.'
            Svc   = 'DiagTrack', 'dmwappushservice' }
        New-SXItem @{ Id = 'Ads'; Tab = 'Privacy'; Sec = 'priv.ads'; Level = 1; Explorer = $true
            Title = 'Sem anúncios no Iniciar, Explorador e tela de bloqueio', 'No ads in Start, Explorer and lock screen'
            Desc  = 'Sem apps promovidos, dicas, sugestões e avisos de conta no Iniciar, Explorador, Configurações e tela de bloqueio.', 'No promoted apps, tips, suggestions or account notices in Start, Explorer, Settings and the lock screen.'
            Info  = 'ContentDeliveryManager (instalação silenciosa de apps, dicas e conteúdo sugerido em Iniciar, Configurações e tela de bloqueio), recomendações e avisos de conta no Iniciar, anúncios de sincronização no Explorador, tela "Vamos concluir a configuração" e recursos de consumidor.', 'ContentDeliveryManager (silent app installs, tips and suggested content in Start, Settings and lock screen), Start recommendations and account nags, sync ads in Explorer, the "finish setting up" screen and consumer features.'
            Reg   = "$cdm|SilentInstalledAppsEnabled|0", "$cdm|PreInstalledAppsEnabled|0", "$cdm|OemPreInstalledAppsEnabled|0", "$cdm|SystemPaneSuggestionsEnabled|0", "$cdm|SoftLandingEnabled|0",
                    "$cdm|RotatingLockScreenOverlayEnabled|0", "$cdm|SubscribedContent-310093Enabled|0", "$cdm|SubscribedContent-338387Enabled|0", "$cdm|SubscribedContent-338388Enabled|0",
                    "$cdm|SubscribedContent-338389Enabled|0", "$cdm|SubscribedContent-338393Enabled|0", "$cdm|SubscribedContent-353694Enabled|0", "$cdm|SubscribedContent-353696Enabled|0",
                    "$SXAdv|Start_IrisRecommendations|0", "$SXAdv|Start_AccountNotifications|0", "$SXAdv|ShowSyncProviderNotifications|0",
                    'HKCU:\Software\Microsoft\Windows\CurrentVersion\UserProfileEngagement|ScoobeSystemSettingEnabled|0',
                    'HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent|DisableWindowsConsumerFeatures|1' }
        New-SXItem @{ Id = 'AiOff'; Tab = 'Privacy'; Sec = 'priv.ads'; Level = 1; Explorer = $true
            Title = 'Copilot, Recall e IA desligados', 'Copilot, Recall and AI off'
            Desc  = 'Desliga Copilot, Recall, Click to Do e a IA do Paint e do Bloco de Notas.', 'Turns off Copilot, Recall, Click to Do and AI in Paint and Notepad.'
            Info  = 'TurnOffWindowsCopilot = 1, DisableAIDataAnalysis = 1, AllowRecallEnablement = 0, DisableClickToDo = 1, botão do Copilot fora da barra, Bloco de Notas DisableAIFeatures = 1 e Paint sem Cocriador, Preenchimento generativo e Criador de imagens.', 'TurnOffWindowsCopilot = 1, DisableAIDataAnalysis = 1, AllowRecallEnablement = 0, DisableClickToDo = 1, Copilot button off the taskbar, Notepad DisableAIFeatures = 1 and Paint without Cocreator, Generative fill and Image Creator.'
            Reg   = 'HKCU:\Software\Policies\Microsoft\Windows\WindowsCopilot|TurnOffWindowsCopilot|1', 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot|TurnOffWindowsCopilot|1',
                    'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI|DisableAIDataAnalysis|1', 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI|AllowRecallEnablement|0',
                    'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI|DisableClickToDo|1', 'HKCU:\Software\Policies\Microsoft\Windows\WindowsAI|DisableAIDataAnalysis|1',
                    "$SXAdv|ShowCopilotButton|0", 'HKLM:\SOFTWARE\Policies\WindowsNotepad|DisableAIFeatures|1',
                    'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Paint|DisableCocreator|1', 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Paint|DisableGenerativeFill|1',
                    'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Paint|DisableImageCreator|1' }
        New-SXItem @{ Id = 'Widgets'; Tab = 'Privacy'; Sec = 'priv.ads'; Level = 1; Explorer = $true
            Title = 'Widgets, notícias e clima desligados', 'Widgets, news and weather off'
            Desc  = 'Desliga o painel de Widgets e o clima da barra de tarefas.', 'Turns off the Widgets board and the taskbar weather.'
            Info  = 'Política AllowNewsAndInterests = 0.', 'AllowNewsAndInterests policy = 0.'
            Reg   = 'HKLM:\SOFTWARE\Policies\Microsoft\Dsh|AllowNewsAndInterests|0' }
        New-SXItem @{ Id = 'WebSearchOff'; Tab = 'Privacy'; Sec = 'priv.search'; Level = 1; Explorer = $true
            Title = 'Pesquisa só no PC, sem Bing', 'Local-only search, no Bing'
            Desc  = 'A pesquisa do Windows mostra só resultados do PC, sem Bing e sem destaques. Cortana desligada.', 'Windows search shows only PC results, no Bing and no highlights. Cortana off.'
            Info  = 'DisableSearchBoxSuggestions = 1, BingSearchEnabled = 0, CortanaConsent = 0, políticas AllowCortana = 0, DisableWebSearch = 1, ConnectedSearchUseWeb = 0 e EnableDynamicContentInWSB = 0, pesquisa em nuvem e histórico de pesquisa desligados.', 'DisableSearchBoxSuggestions = 1, BingSearchEnabled = 0, CortanaConsent = 0, policies AllowCortana = 0, DisableWebSearch = 1, ConnectedSearchUseWeb = 0 and EnableDynamicContentInWSB = 0, cloud search and search history off.'
            Reg   = 'HKCU:\Software\Policies\Microsoft\Windows\Explorer|DisableSearchBoxSuggestions|1', 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search|BingSearchEnabled|0',
                    'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search|CortanaConsent|0', "$wsp|AllowCortana|0", "$wsp|DisableWebSearch|1", "$wsp|ConnectedSearchUseWeb|0", "$wsp|EnableDynamicContentInWSB|0",
                    'HKCU:\Software\Microsoft\Windows\CurrentVersion\SearchSettings|IsDynamicSearchBoxEnabled|0', 'HKCU:\Software\Microsoft\Windows\CurrentVersion\SearchSettings|IsAADCloudSearchEnabled|0',
                    'HKCU:\Software\Microsoft\Windows\CurrentVersion\SearchSettings|IsMSACloudSearchEnabled|0', 'HKCU:\Software\Microsoft\Windows\CurrentVersion\SearchSettings|IsDeviceSearchHistoryEnabled|0' }
        New-SXItem @{ Id = 'Privacy'; Tab = 'Privacy'; Sec = 'priv.perm'; Level = 1
            Title = 'Permissões de apps e privacidade', 'App permissions and privacy'
            Desc  = 'Bloqueia o acesso de apps a localização, contatos, e-mail, calendário e afins. Microfone e câmera continuam liberados.', 'Blocks app access to location, contacts, email, calendar and similar. Microphone and camera stay allowed.'
            Info  = 'Bloqueia para apps: localização, notificações, conta, contatos, calendário, chamadas, e-mail, tarefas, mensagens, rádios, outros dispositivos e diagnóstico de apps. Bloqueia captura de tela por apps da Store e desliga fala online e personalização de escrita e digitação.', 'Blocks for apps: location, notifications, account, contacts, calendar, calls, email, tasks, messaging, radios, other devices and app diagnostics. Blocks screen capture by Store apps and turns off online speech and inking and typing personalization.'
            Apply = {
                $lm = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore'
                $cu = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore'
                foreach ($c in 'location', 'userNotificationListener', 'userAccountInformation', 'contacts', 'appointments', 'phoneCall', 'phoneCallHistory', 'email', 'userDataTasks', 'chat', 'radios', 'bluetoothSync', 'appDiagnostics') {
                    Set-Reg "$lm\$c" 'Value' 'Deny' 'String'
                    Set-Reg "$cu\$c" 'Value' 'Deny' 'String'
                }
                foreach ($c in 'graphicsCaptureProgrammatic', 'graphicsCaptureWithoutBorder') {
                    Set-Reg "$cu\$c" 'Value' 'Deny' 'String'
                    Set-Reg "$cu\$c\NonPackaged" 'Value' 'Allow' 'String'
                }
                foreach ($c in 'microphone', 'webcam') {
                    Set-Reg "$lm\$c" 'Value' 'Allow' 'String'
                    Set-Reg "$cu\$c" 'Value' 'Allow' 'String'
                    Set-Reg "$cu\$c\NonPackaged" 'Value' 'Allow' 'String'
                }
                Set-Reg 'HKCU:\Software\Microsoft\Speech_OneCore\Settings\OnlineSpeechPrivacy' 'HasAccepted' 0
                Set-Reg 'HKCU:\Software\Microsoft\InputPersonalization' 'RestrictImplicitInkCollection' 1
                Set-Reg 'HKCU:\Software\Microsoft\InputPersonalization' 'RestrictImplicitTextCollection' 1
                Set-Reg 'HKCU:\Software\Microsoft\InputPersonalization\TrainedDataStore' 'HarvestContacts' 0
                Set-Reg 'HKCU:\Software\Microsoft\Personalization\Settings' 'AcceptedPrivacyPolicy' 0
                Set-Reg 'HKCU:\Software\Microsoft\Input\TIPC' 'Enabled' 0
                Log (T 'Permissões bloqueadas (microfone e câmera liberados), fala online e personalização de escrita desligadas' 'Permissions blocked (microphone and camera allowed), online speech and inking personalization off') 'OK'
            }
            Test = {
                ((Get-RegValue 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\location' 'Value') -eq 'Deny') -and
                ((Get-RegValue 'HKCU:\Software\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\contacts' 'Value') -eq 'Deny') -and
                ((Get-RegValue 'HKCU:\Software\Microsoft\Speech_OneCore\Settings\OnlineSpeechPrivacy' 'HasAccepted') -eq 0)
            } }
        New-SXItem @{ Id = 'BackgroundApps'; Tab = 'Privacy'; Sec = 'priv.perm'; Level = 2
            Title = 'Apps em segundo plano desligados', 'Background apps off'
            Desc  = 'Apps da Microsoft Store não rodam em segundo plano.', 'Microsoft Store apps do not run in the background.'
            Info  = 'GlobalUserDisabled = 1 e BackgroundAppGlobalToggle = 0. Programas instalados fora da Store (Discord, Steam) não mudam.', 'GlobalUserDisabled = 1 and BackgroundAppGlobalToggle = 0. Programs installed outside the Store (Discord, Steam) are not affected.'
            Reg   = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications|GlobalUserDisabled|1', 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search|BackgroundAppGlobalToggle|0' }
        New-SXItem @{ Id = 'EdgeTelemetry'; Tab = 'Privacy'; Sec = 'priv.apps'; Level = 1
            Title = 'Edge sem telemetria', 'Edge without telemetry'
            Desc  = 'Desliga dados de diagnóstico, personalização e feedback do Edge.', 'Turns off Edge diagnostic data, personalization and feedback.'
            Info  = 'Políticas do Edge: DiagnosticData = 0, PersonalizationReportingEnabled = 0, UserFeedbackAllowed = 0, ConfigureDoNotTrack = 1, AlternateErrorPagesEnabled = 0, ResolveNavigationErrorsUseWebService = 0 e SpotlightExperiencesAndRecommendationsEnabled = 0. O Edge passa a mostrar "Gerenciado pela organização".', 'Edge policies: DiagnosticData = 0, PersonalizationReportingEnabled = 0, UserFeedbackAllowed = 0, ConfigureDoNotTrack = 1, AlternateErrorPagesEnabled = 0, ResolveNavigationErrorsUseWebService = 0 and SpotlightExperiencesAndRecommendationsEnabled = 0. Edge will show "Managed by your organization".'
            Reg   = "$edge|DiagnosticData|0", "$edge|PersonalizationReportingEnabled|0", "$edge|UserFeedbackAllowed|0", "$edge|ConfigureDoNotTrack|1",
                    "$edge|AlternateErrorPagesEnabled|0", "$edge|ResolveNavigationErrorsUseWebService|0", "$edge|SpotlightExperiencesAndRecommendationsEnabled|0" }
        New-SXItem @{ Id = 'EdgeLite'; Tab = 'Privacy'; Sec = 'priv.apps'; Level = 2
            Title = 'Edge leve', 'Lightweight Edge'
            Desc  = 'Desliga Startup Boost, execução em segundo plano, barra lateral, compras e recompensas do Edge.', 'Turns off Edge Startup Boost, background mode, sidebar, shopping and rewards.'
            Info  = 'StartupBoostEnabled, BackgroundModeEnabled, HubsSidebarEnabled, EdgeShoppingAssistantEnabled, ShowRecommendationsEnabled, NewTabPageContentEnabled, ShowMicrosoftRewards, CopilotPageContext e DiscoverPageContextEnabled = 0.', 'StartupBoostEnabled, BackgroundModeEnabled, HubsSidebarEnabled, EdgeShoppingAssistantEnabled, ShowRecommendationsEnabled, NewTabPageContentEnabled, ShowMicrosoftRewards, CopilotPageContext and DiscoverPageContextEnabled = 0.'
            Reg   = "$edge|StartupBoostEnabled|0", "$edge|BackgroundModeEnabled|0", "$edge|HubsSidebarEnabled|0", "$edge|EdgeShoppingAssistantEnabled|0", "$edge|ShowRecommendationsEnabled|0",
                    "$edge|NewTabPageContentEnabled|0", "$edge|ShowMicrosoftRewards|0", "$edge|CopilotPageContext|0", "$edge|DiscoverPageContextEnabled|0" }
        New-SXItem @{ Id = 'ChromeTelemetry'; Tab = 'Privacy'; Sec = 'priv.apps'; Level = 2; Need = 'chrome'
            Title = 'Chrome sem telemetria', 'Chrome without telemetry'
            Desc  = 'Desliga relatórios de uso, a ferramenta de limpeza e a coleta de URLs do Chrome.', 'Turns off Chrome usage reports, the cleanup tool and URL collection.'
            Info  = 'Políticas: MetricsReportingEnabled, ChromeCleanupReportingEnabled, ChromeCleanupEnabled, UserFeedbackAllowed, UrlKeyedAnonymizedDataCollectionEnabled, SafeBrowsingExtendedReportingEnabled e BackgroundModeEnabled = 0.', 'Policies: MetricsReportingEnabled, ChromeCleanupReportingEnabled, ChromeCleanupEnabled, UserFeedbackAllowed, UrlKeyedAnonymizedDataCollectionEnabled, SafeBrowsingExtendedReportingEnabled and BackgroundModeEnabled = 0.'
            Reg   = 'HKLM:\SOFTWARE\Policies\Google\Chrome|MetricsReportingEnabled|0', 'HKLM:\SOFTWARE\Policies\Google\Chrome|ChromeCleanupReportingEnabled|0',
                    'HKLM:\SOFTWARE\Policies\Google\Chrome|ChromeCleanupEnabled|0', 'HKLM:\SOFTWARE\Policies\Google\Chrome|UserFeedbackAllowed|0',
                    'HKLM:\SOFTWARE\Policies\Google\Chrome|UrlKeyedAnonymizedDataCollectionEnabled|0', 'HKLM:\SOFTWARE\Policies\Google\Chrome|SafeBrowsingExtendedReportingEnabled|0',
                    'HKLM:\SOFTWARE\Policies\Google\Chrome|BackgroundModeEnabled|0' }
        New-SXItem @{ Id = 'BraveTelemetry'; Tab = 'Privacy'; Sec = 'priv.apps'; Level = 2; Need = 'brave'
            Title = 'Brave sem telemetria', 'Brave without telemetry'
            Desc  = 'Desliga P3A, ping de estatísticas, Web Discovery e relatórios de uso do Brave.', 'Turns off Brave P3A, stats ping, Web Discovery and usage reports.'
            Info  = 'Políticas: MetricsReportingEnabled, BraveP3AEnabled, BraveStatsPingEnabled e BraveWebDiscoveryEnabled = 0.', 'Policies: MetricsReportingEnabled, BraveP3AEnabled, BraveStatsPingEnabled and BraveWebDiscoveryEnabled = 0.'
            Reg   = 'HKLM:\SOFTWARE\Policies\BraveSoftware\Brave|MetricsReportingEnabled|0', 'HKLM:\SOFTWARE\Policies\BraveSoftware\Brave|BraveP3AEnabled|0',
                    'HKLM:\SOFTWARE\Policies\BraveSoftware\Brave|BraveStatsPingEnabled|0', 'HKLM:\SOFTWARE\Policies\BraveSoftware\Brave|BraveWebDiscoveryEnabled|0' }
        New-SXItem @{ Id = 'BraveLite'; Tab = 'Privacy'; Sec = 'priv.apps'; Level = 3; Need = 'brave'
            Title = 'Brave leve', 'Lightweight Brave'
            Desc  = 'Desliga Rewards, Carteira, VPN, Leo (IA), News e Talk do Brave.', 'Turns off Brave Rewards, Wallet, VPN, Leo (AI), News and Talk.'
            Info  = 'Políticas: BraveRewardsDisabled, BraveWalletDisabled, BraveVPNDisabled, BraveNewsDisabled e BraveTalkDisabled = 1 e BraveAIChatEnabled = 0.', 'Policies: BraveRewardsDisabled, BraveWalletDisabled, BraveVPNDisabled, BraveNewsDisabled and BraveTalkDisabled = 1 and BraveAIChatEnabled = 0.'
            Reg   = 'HKLM:\SOFTWARE\Policies\BraveSoftware\Brave|BraveRewardsDisabled|1', 'HKLM:\SOFTWARE\Policies\BraveSoftware\Brave|BraveWalletDisabled|1',
                    'HKLM:\SOFTWARE\Policies\BraveSoftware\Brave|BraveVPNDisabled|1', 'HKLM:\SOFTWARE\Policies\BraveSoftware\Brave|BraveNewsDisabled|1',
                    'HKLM:\SOFTWARE\Policies\BraveSoftware\Brave|BraveTalkDisabled|1', 'HKLM:\SOFTWARE\Policies\BraveSoftware\Brave|BraveAIChatEnabled|0' }
        New-SXItem @{ Id = 'FirefoxTelemetry'; Tab = 'Privacy'; Sec = 'priv.apps'; Level = 2; Need = 'firefox'
            Title = 'Firefox sem telemetria', 'Firefox without telemetry'
            Desc  = 'Desliga telemetria, estudos, agente de navegador padrão e comandos de feedback do Firefox.', 'Turns off Firefox telemetry, studies, default browser agent and feedback commands.'
            Info  = 'Políticas: DisableTelemetry, DisableFirefoxStudies, DisableDefaultBrowserAgent e DisableFeedbackCommands = 1.', 'Policies: DisableTelemetry, DisableFirefoxStudies, DisableDefaultBrowserAgent and DisableFeedbackCommands = 1.'
            Reg   = 'HKLM:\SOFTWARE\Policies\Mozilla\Firefox|DisableTelemetry|1', 'HKLM:\SOFTWARE\Policies\Mozilla\Firefox|DisableFirefoxStudies|1',
                    'HKLM:\SOFTWARE\Policies\Mozilla\Firefox|DisableDefaultBrowserAgent|1', 'HKLM:\SOFTWARE\Policies\Mozilla\Firefox|DisableFeedbackCommands|1' }
        New-SXItem @{ Id = 'OfficeTelemetry'; Tab = 'Privacy'; Sec = 'priv.apps'; Level = 1; Need = 'office'
            Title = 'Office sem telemetria', 'Office without telemetry'
            Desc  = 'Desliga diagnóstico, CEIP, pesquisas e feedback do Microsoft Office.', 'Turns off Microsoft Office diagnostics, CEIP, surveys and feedback.'
            Info  = 'SendTelemetry = 3, DisableTelemetry = 1, QMEnable = 0, feedback e pesquisas desligados, logs do OSM desligados e tarefas OfficeTelemetryAgent desativadas.', 'SendTelemetry = 3, DisableTelemetry = 1, QMEnable = 0, feedback and surveys off, OSM logging off and OfficeTelemetryAgent tasks disabled.'
            Reg   = "$ofc\16.0\Common\ClientTelemetry|DisableTelemetry|1", "$ofc\16.0\Common\ClientTelemetry|SendTelemetry|3", "$ofc\Common\ClientTelemetry|DisableTelemetry|1",
                    "$ofc\Common\ClientTelemetry|SendTelemetry|3", "$ofc\16.0\Common|QMEnable|0", "$ofc\16.0\Common\Feedback|Enabled|0", "$ofc\16.0\Common\Feedback|SurveyEnabled|0",
                    "$ofc\16.0\osm|Enablelogging|0", "$ofc\16.0\osm|EnableUpload|0"
            Tasks = '\Microsoft\Office\|OfficeTelemetryAgentLogOn2016', '\Microsoft\Office\|OfficeTelemetryAgentFallBack2016' }
        New-SXItem @{ Id = 'DevTelemetry'; Tab = 'Privacy'; Sec = 'priv.apps'; Level = 1
            Title = 'Visual Studio, VS Code, .NET e PowerShell 7 sem telemetria', 'Visual Studio, VS Code, .NET and PowerShell 7 without telemetry'
            Desc  = 'Desliga a telemetria dessas ferramentas pelas opções oficiais de cada uma.', 'Turns off telemetry for these tools through their official opt-outs.'
            Info  = 'Visual Studio: SQM OptIn = 0, TurnOffSwitch = 1 e caixa de feedback desligada. VS Code: política TelemetryLevel = off. .NET e PowerShell 7: variáveis DOTNET_CLI_TELEMETRY_OPTOUT e POWERSHELL_TELEMETRY_OPTOUT = 1.', 'Visual Studio: SQM OptIn = 0, TurnOffSwitch = 1 and feedback dialog off. VS Code: TelemetryLevel policy = off. .NET and PowerShell 7: DOTNET_CLI_TELEMETRY_OPTOUT and POWERSHELL_TELEMETRY_OPTOUT variables = 1.'
            Reg   = 'HKLM:\SOFTWARE\Policies\Microsoft\VisualStudio\SQM|OptIn|0', 'HKLM:\SOFTWARE\Policies\Microsoft\VisualStudio\Feedback|DisableFeedbackDialog|1',
                    'HKLM:\SOFTWARE\Policies\Microsoft\VisualStudio\Feedback|DisableEmailInput|1', 'HKLM:\SOFTWARE\Policies\Microsoft\VisualStudio\Feedback|DisableScreenshotCapture|1',
                    'HKCU:\Software\Microsoft\VisualStudio\Telemetry|TurnOffSwitch|1', 'HKLM:\SOFTWARE\Policies\Microsoft\VSCode|TelemetryLevel|off|String',
                    'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Environment|DOTNET_CLI_TELEMETRY_OPTOUT|1|String',
                    'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Environment|POWERSHELL_TELEMETRY_OPTOUT|1|String'
            Apply = { [SXNative]::Broadcast('Environment') } }
        New-SXItem @{ Id = 'NvidiaTelemetry'; Tab = 'Privacy'; Sec = 'priv.apps'; Level = 1; Need = 'nvidia'
            Title = 'NVIDIA sem telemetria', 'NVIDIA without telemetry'
            Desc  = 'Desliga a coleta de dados do driver e do NVIDIA App. Configurações de vídeo não mudam.', 'Turns off data collection in the driver and NVIDIA App. Graphics settings are not changed.'
            Info  = 'OptInOrOutPreference = 0, FTS EnableRID44231, EnableRID64640 e EnableRID66610 = 0, tarefas NvTm* e serviço NvTelemetryContainer desativados.', 'OptInOrOutPreference = 0, FTS EnableRID44231, EnableRID64640 and EnableRID66610 = 0, NvTm* tasks and NvTelemetryContainer service disabled.'
            Reg   = 'HKLM:\SOFTWARE\NVIDIA Corporation\NvControlPanel2\Client|OptInOrOutPreference|0', 'HKLM:\SOFTWARE\NVIDIA Corporation\Global\FTS|EnableRID44231|0',
                    'HKLM:\SOFTWARE\NVIDIA Corporation\Global\FTS|EnableRID64640|0', 'HKLM:\SOFTWARE\NVIDIA Corporation\Global\FTS|EnableRID66610|0'
            Svc   = 'NvTelemetryContainer'
            Tasks = '*|NvTm*' }
        New-SXItem @{ Id = 'ErrorReporting'; Tab = 'Privacy'; Sec = 'priv.svc'; Level = 2
            Title = 'Relatório de Erros desligado', 'Error Reporting off'
            Desc  = 'Desliga o Relatório de Erros do Windows.', 'Turns off Windows Error Reporting.'
            Info  = 'Serviço WerSvc desativado e Windows Error Reporting Disabled = 1 (configuração e política).', 'WerSvc service disabled and Windows Error Reporting Disabled = 1 (setting and policy).'
            Svc   = 'WerSvc'
            Reg   = 'HKLM:\SOFTWARE\Microsoft\Windows\Windows Error Reporting|Disabled|1', 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Error Reporting|Disabled|1' }
        New-SXItem @{ Id = 'SearchIndexOff'; Tab = 'Privacy'; Sec = 'priv.svc'; Level = 0
            Title = 'Indexação da pesquisa desligada', 'Search indexing off'
            Desc  = 'Desativa a indexação do Windows Search.', 'Disables Windows Search indexing.'
            Info  = 'Serviço WSearch desativado. A pesquisa de arquivos fica mais lenta.', 'WSearch service disabled. File search gets slower.'
            Svc   = 'WSearch' }

        # =============================== INTERFACE ===============================
        New-SXItem @{ Id = 'StartClean'; Tab = 'Interface'; Sec = 'ui.start'; Level = 2; Explorer = $true
            Title = 'Iniciar limpo e compacto', 'Clean, compact Start'
            Desc  = 'Layout com mais fixados, sem recentes, mais usados, recém-adicionados e recomendações.', 'More pins layout, without recent, most used, recently added or recommendations.'
            Info  = 'Start_Layout = 1, Start_TrackProgs = 0, HideRecentlyAddedApps = 1, Start_IrisRecommendations = 0 e Start_AccountNotifications = 0.', 'Start_Layout = 1, Start_TrackProgs = 0, HideRecentlyAddedApps = 1, Start_IrisRecommendations = 0 and Start_AccountNotifications = 0.'
            Reg   = "$SXAdv|Start_Layout|1", "$SXAdv|Start_TrackProgs|0", "$SXAdv|Start_IrisRecommendations|0", "$SXAdv|Start_AccountNotifications|0",
                    'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Explorer|HideRecentlyAddedApps|1' }
        New-SXItem @{ Id = 'StartNoRecommended'; Tab = 'Interface'; Sec = 'ui.start'; Level = 0; Explorer = $true
            Title = 'Esconder a seção Recomendados', 'Hide the Recommended section'
            Desc  = 'Esconde a seção Recomendados do Iniciar.', 'Hides the Recommended section in Start.'
            Info  = 'HideRecommendedSection = 1 (política e PolicyManager) e IsEducationEnvironment = 1.', 'HideRecommendedSection = 1 (policy and PolicyManager) and IsEducationEnvironment = 1.'
            Reg   = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Explorer|HideRecommendedSection|1', 'HKLM:\SOFTWARE\Microsoft\PolicyManager\current\device\Start|HideRecommendedSection|1',
                    'HKLM:\SOFTWARE\Microsoft\PolicyManager\current\device\Education|IsEducationEnvironment|1' }
        New-SXItem @{ Id = 'TaskbarClean'; Tab = 'Interface'; Sec = 'ui.taskbar'; Level = 3; Explorer = $true
            Title = 'Barra de tarefas minimalista', 'Minimal taskbar'
            Desc  = 'Tira a caixa de pesquisa e o botão Visão de Tarefas da barra de tarefas.', 'Removes the search box and Task View button from the taskbar.'
            Info  = 'SearchboxTaskbarMode = 0 e ShowTaskViewButton = 0.', 'SearchboxTaskbarMode = 0 and ShowTaskViewButton = 0.'
            Reg   = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search|SearchboxTaskbarMode|0', "$SXAdv|ShowTaskViewButton|0" }
        New-SXItem @{ Id = 'EndTask'; Tab = 'Interface'; Sec = 'ui.taskbar'; Level = 1; Explorer = $true
            Title = 'Finalizar tarefa na barra de tarefas', 'End task on the taskbar'
            Desc  = 'Adiciona Finalizar tarefa ao clicar com o botão direito num app na barra de tarefas.', 'Adds End task when right-clicking an app on the taskbar.'
            Info  = 'TaskbarEndTask = 1.', 'TaskbarEndTask = 1.'
            Reg   = "$SXAdv\TaskbarDeveloperSettings|TaskbarEndTask|1" }
        New-SXItem @{ Id = 'TaskbarLeft'; Tab = 'Interface'; Sec = 'ui.taskbar'; Live = $true
            Title = 'Iniciar à esquerda', 'Start on the left'
            Desc  = 'Botão Iniciar e ícones alinhados à esquerda.', 'Start button and icons aligned left.'
            LiveGet = { (Get-RegValue $SXAdv 'TaskbarAl') -eq 0 }
            LiveSet = { param($On) Set-RegRaw $SXAdv 'TaskbarAl' $(if ($On) { 0 } else { 1 }); [SXNative]::Broadcast('TraySettings') } }
        New-SXItem @{ Id = 'ExplorerThisPC'; Tab = 'Interface'; Sec = 'ui.explorer'; Level = 1
            Title = 'Explorador abre em Este Computador', 'Explorer opens to This PC'
            Desc  = 'O Explorador abre em Este Computador em vez de Início.', 'File Explorer opens to This PC instead of Home.'
            Reg   = "$SXAdv|LaunchTo|1" }
        New-SXItem @{ Id = 'QuickAccessClean'; Tab = 'Interface'; Sec = 'ui.explorer'; Level = 2; Explorer = $true
            Title = 'Sem histórico de arquivos recentes', 'No recent files history'
            Desc  = 'O Explorador e o Iniciar não listam arquivos e pastas abertos recentemente.', 'File Explorer and Start do not list recently opened files and folders.'
            Info  = 'ShowRecent = 0, ShowFrequent = 0 e Start_TrackDocs = 0.', 'ShowRecent = 0, ShowFrequent = 0 and Start_TrackDocs = 0.'
            Reg   = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer|ShowRecent|0', 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer|ShowFrequent|0', "$SXAdv|Start_TrackDocs|0" }
        New-SXItem @{ Id = 'FileExt'; Tab = 'Interface'; Sec = 'ui.explorer'; Live = $true
            Title = 'Mostrar extensões de arquivo', 'Show file extensions'
            Desc  = 'Mostra a extensão no nome dos arquivos (.exe, .zip, .pdf).', 'Shows the extension in file names (.exe, .zip, .pdf).'
            LiveGet = { (Get-RegValue $SXAdv 'HideFileExt') -eq 0 }
            LiveSet = { param($On) Set-RegRaw $SXAdv 'HideFileExt' $(if ($On) { 0 } else { 1 }); [SXNative]::RefreshShell() } }
        New-SXItem @{ Id = 'HiddenFiles'; Tab = 'Interface'; Sec = 'ui.explorer'; Live = $true
            Title = 'Mostrar arquivos ocultos', 'Show hidden files'
            Desc  = 'Mostra arquivos e pastas ocultos, como AppData.', 'Shows hidden files and folders, like AppData.'
            LiveGet = { (Get-RegValue $SXAdv 'Hidden') -eq 1 }
            LiveSet = { param($On) Set-RegRaw $SXAdv 'Hidden' $(if ($On) { 1 } else { 2 }); [SXNative]::RefreshShell() } }
        New-SXItem @{ Id = 'ClassicMenu'; Tab = 'Interface'; Sec = 'ui.explorer'; Live = $true
            Title = 'Menu clássico no botão direito', 'Classic right-click menu'
            Desc  = 'Menu completo do Windows 10 no botão direito, sem "Mostrar mais opções".', 'Full Windows 10 right-click menu, without "Show more options".'
            LiveGet = { Test-Path -LiteralPath "$SXClassicMenu\InprocServer32" }
            LiveSet = { param($On)
                if ($On) { New-Item -Path "$SXClassicMenu\InprocServer32" -Force | Out-Null; Set-ItemProperty -LiteralPath "$SXClassicMenu\InprocServer32" -Name '(default)' -Value '' }
                elseif (Test-Path -LiteralPath $SXClassicMenu) { Remove-Item -LiteralPath $SXClassicMenu -Recurse -Force } } }
        New-SXItem @{ Id = 'NotificationsOff'; Tab = 'Interface'; Sec = 'ui.notif'; Level = 0
            Title = 'Notificações desligadas', 'Notifications off'
            Desc  = 'Desliga todas as notificações, inclusive na tela de bloqueio.', 'Turns off all notifications, including on the lock screen.'
            Info  = 'ToastEnabled = 0 e NOC_GLOBAL_SETTING_ALLOW_TOASTS_ABOVE_LOCK = 0.', 'ToastEnabled = 0 and NOC_GLOBAL_SETTING_ALLOW_TOASTS_ABOVE_LOCK = 0.'
            Reg   = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\PushNotifications|ToastEnabled|0', 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Notifications\Settings|NOC_GLOBAL_SETTING_ALLOW_TOASTS_ABOVE_LOCK|0' }
        New-SXItem @{ Id = 'WindowsUx'; Tab = 'Interface'; Sec = 'ui.fx'; Level = 1
            Title = 'Menus sem atraso', 'No menu delay'
            Desc  = 'Menus abrem sem atraso e a janela aparece inteira ao arrastar.', 'Menus open without delay and windows show their content while dragging.'
            Info  = 'MenuShowDelay = 0 e DragFullWindows = 1.', 'MenuShowDelay = 0 and DragFullWindows = 1.'
            Reg   = 'HKCU:\Control Panel\Desktop|MenuShowDelay|0|String', 'HKCU:\Control Panel\Desktop|DragFullWindows|1|String'
            Apply = { [SXNative]::SetUi(0x0025, 1); [SXNative]::SetUi(0x006B, 0) } }
        New-SXItem @{ Id = 'VisualFx'; Tab = 'Interface'; Sec = 'ui.fx'; Level = 3; Explorer = $true
            Title = 'Efeitos visuais leves', 'Light visual effects'
            Desc  = 'Desliga animações, sombras, transparência e Aero Peek. Mantém ClearType e miniaturas.', 'Turns off animations, shadows, transparency and Aero Peek. Keeps ClearType and thumbnails.'
            Info  = 'Opções de desempenho personalizadas: ficam ligados só ClearType, miniaturas e conteúdo da janela ao arrastar.', 'Custom performance options: only ClearType, thumbnails and window contents while dragging stay on.'
            Reg   = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\VisualEffects|VisualFXSetting|3', 'HKCU:\Control Panel\Desktop\WindowMetrics|MinAnimate|0|String',
                    "$SXAdv|TaskbarAnimations|0", "$SXAdv|ListviewAlphaSelect|0", "$SXAdv|ListviewShadow|0", "$SXAdv|IconsOnly|0",
                    'HKCU:\Software\Microsoft\Windows\DWM|EnableAeroPeek|0', "$SXPersonalize|EnableTransparency|0"
            Apply = {
                $d = 'HKCU:\Control Panel\Desktop'
                Set-Reg $d 'UserPreferencesMask' ([byte[]](0x90, 0x12, 0x03, 0x80, 0x10, 0x00, 0x00, 0x00)) 'Binary'
                Set-Reg $d 'DragFullWindows' '1' 'String'
                Set-Reg $d 'FontSmoothing' '2' 'String'
                [SXNative]::SetMinAnimate($false)
                foreach ($spi in 0x1003, 0x1005, 0x1007, 0x1015, 0x1017, 0x101B, 0x1025, 0x1043) { [SXNative]::SetPv($spi, 0) }
                [SXNative]::SetUi(0x0025, 1)
                [SXNative]::SetUi(0x004B, 1)
                [SXNative]::SetPv(0x200B, 2)
                Log (T 'Efeitos visuais em modo desempenho (ClearType mantido)' 'Visual effects in performance mode (ClearType kept)') 'OK'
            } }
        New-SXItem @{ Id = 'WuDrivers'; Tab = 'Interface'; Sec = 'ui.wu'; Level = 1
            Title = 'Windows Update sem drivers', 'Windows Update without drivers'
            Desc  = 'O Windows Update não instala drivers. Atualizações do sistema continuam.', 'Windows Update does not install drivers. System updates continue.'
            Info  = 'ExcludeWUDriversInQualityUpdate = 1, SearchOrderConfig = 0, DontSearchWindowsUpdate = 1 e PreventDeviceMetadataFromNetwork = 1.', 'ExcludeWUDriversInQualityUpdate = 1, SearchOrderConfig = 0, DontSearchWindowsUpdate = 1 and PreventDeviceMetadataFromNetwork = 1.'
            Reg   = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate|ExcludeWUDriversInQualityUpdate|1', 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\DriverSearching|SearchOrderConfig|0',
                    'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DriverSearching|DontSearchWindowsUpdate|1', 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Device Metadata|PreventDeviceMetadataFromNetwork|1' }
        New-SXItem @{ Id = 'DeliveryOpt'; Tab = 'Interface'; Sec = 'ui.wu'; Level = 1
            Title = 'Sem compartilhamento de updates (P2P)', 'No update sharing (P2P)'
            Desc  = 'O PC não envia atualizações para outros PCs (Otimização de Entrega).', 'The PC does not send updates to other PCs (Delivery Optimization).'
            Info  = 'Política DODownloadMode = 0 (só HTTP).', 'DODownloadMode policy = 0 (HTTP only).'
            Reg   = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DeliveryOptimization|DODownloadMode|0' }
        New-SXItem @{ Id = 'WuManual'; Tab = 'Interface'; Sec = 'ui.wu'; Level = 3
            Title = 'Windows Update manual', 'Manual Windows Update'
            Desc  = 'Atualizações só baixam e instalam quando você manda, sem reinício automático.', 'Updates only download and install when you say so, no automatic restarts.'
            Info  = 'AUOptions = 2, NoAutoRebootWithLoggedOnUsers = 1 e "Receber as atualizações assim que disponíveis" desligado. O serviço do Windows Update continua ativo.', 'AUOptions = 2, NoAutoRebootWithLoggedOnUsers = 1 and "Get the latest updates as soon as they are available" off. The Windows Update service stays on.'
            Reg   = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU|NoAutoUpdate|0', 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU|AUOptions|2',
                    'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU|NoAutoRebootWithLoggedOnUsers|1', 'HKLM:\SOFTWARE\Microsoft\WindowsUpdate\UX\Settings|IsContinuousInnovationOptedIn|0' }

        # =============================== REDE E INPUT ===============================
        New-SXItem @{ Id = 'NicPower'; Tab = 'Net'; Sec = 'net.net'; Level = 1; Need = 'ethernet'
            Title = 'Placa de rede sem economia de energia', 'Network card without power saving'
            Desc  = 'Desliga EEE, Green Ethernet e outras economias de energia da placa Ethernet.', 'Turns off EEE, Green Ethernet and other Ethernet power saving.'
            Info  = 'Energy-Efficient Ethernet, Advanced EEE, Green Ethernet, Power Saving Mode, Gigabit Lite, Auto Disable Gigabit, Reduce Speed On Power Down, ULP e Selective Suspend. A conexão cai por alguns segundos ao aplicar.', 'Energy-Efficient Ethernet, Advanced EEE, Green Ethernet, Power Saving Mode, Gigabit Lite, Auto Disable Gigabit, Reduce Speed On Power Down, ULP and Selective Suspend. The connection drops for a few seconds when applied.'
            Apply = { Set-NicKeywords (Get-NicPowerMap) }
            Test = { Test-NicKeywords (Get-NicPowerMap) } }
        New-SXItem @{ Id = 'WifiPower'; Tab = 'Net'; Sec = 'net.net'; Level = 1; Need = 'wifi'
            Title = 'Wi-Fi sem economia de energia', 'Wi-Fi without power saving'
            Desc  = 'Placa Wi-Fi em desempenho máximo na tomada.', 'Wi-Fi card at maximum performance when plugged in.'
            Info  = 'Plano de energia > Configurações do adaptador sem fio > Modo de economia de energia = Desempenho máximo (na tomada).', 'Power plan > Wireless adapter settings > Power saving mode = Maximum performance (plugged in).'
            Apply = {
                & powercfg.exe /setacvalueindex scheme_current 19cbb8fa-5279-450e-9fac-8a3d5fedd0c1 12bbebe6-58d6-4636-95bb-3217ef867c1a 0 2>&1 | Out-Null
                & powercfg.exe /setactive scheme_current 2>&1 | Out-Null
                Log (T 'Wi-Fi em desempenho máximo na tomada' 'Wi-Fi at maximum performance when plugged in') 'OK'
            }
            Test = { (Get-PowerAc '19cbb8fa-5279-450e-9fac-8a3d5fedd0c1' '12bbebe6-58d6-4636-95bb-3217ef867c1a') -eq 0 } }
        New-SXItem @{ Id = 'DnsBest'; Tab = 'Net'; Sec = 'net.dns'; Level = 3
            Title = 'Usar o DNS mais rápido', 'Use the fastest DNS'
            Desc  = 'Testa Cloudflare, Google, Quad9, OpenDNS e o DNS atual e usa o mais rápido.', 'Tests Cloudflare, Google, Quad9, OpenDNS and the current DNS and uses the fastest.'
            Info  = 'Só troca se o mais rápido for pelo menos 15% melhor que o atual. DNS da sua rede (Pi-hole, AdGuard Home) é mantido. O Desfazer volta o DNS anterior.', 'Only switches if the fastest is at least 15% better than the current one. A DNS on your network (Pi-hole, AdGuard Home) is kept. Undo restores the previous DNS.'
            Apply = { Invoke-DnsBest } }
        New-SXItem @{ Id = 'MouseAccel'; Tab = 'Net'; Sec = 'net.input'; Level = 1
            Title = 'Mouse sem aceleração', 'No mouse acceleration'
            Desc  = 'Desliga "Aprimorar precisão do ponteiro".', 'Turns off "Enhance pointer precision".'
            Info  = 'MouseSpeed, MouseThreshold1 e MouseThreshold2 = 0.', 'MouseSpeed, MouseThreshold1 and MouseThreshold2 = 0.'
            Reg   = 'HKCU:\Control Panel\Mouse|MouseSpeed|0|String', 'HKCU:\Control Panel\Mouse|MouseThreshold1|0|String', 'HKCU:\Control Panel\Mouse|MouseThreshold2|0|String'
            Apply = { [SXNative]::SetMouseAccel(0, 0, 0) } }
        New-SXItem @{ Id = 'StickyKeys'; Tab = 'Net'; Sec = 'net.input'; Level = 1
            Title = 'Teclas de Aderência desligadas', 'Sticky Keys off'
            Desc  = 'Desliga Teclas de Aderência, de Filtro e de Alternância e os atalhos que religam elas.', 'Turns off Sticky, Filter and Toggle Keys and the shortcuts that turn them back on.'
            Info  = 'Inclui Shift 5 vezes e Shift direito segurado.', 'Includes pressing Shift 5 times and holding right Shift.'
            Reg   = 'HKCU:\Control Panel\Accessibility\StickyKeys|Flags|506|String', 'HKCU:\Control Panel\Accessibility\Keyboard Response|Flags|122|String', 'HKCU:\Control Panel\Accessibility\ToggleKeys|Flags|58|String' }
        New-SXItem @{ Id = 'UsbHidPower'; Tab = 'Net'; Sec = 'net.input'; Level = 2; Badges = 'REINICIAR'; Reboot = $true
            Title = 'USB e HID sem economia de energia', 'USB and HID without power saving'
            Desc  = 'Mouse, teclado, controle e hubs USB nunca entram em suspensão.', 'Mouse, keyboard, controller and USB hubs never go to sleep.'
            Info  = 'Desmarca "O computador pode desligar o dispositivo para economizar energia" e desliga o modo ocioso D3 (EnhancedPowerManagementEnabled e AllowIdleIrpInD3 = 0) nos dispositivos USB e HID conectados.', 'Unchecks "Allow the computer to turn off this device to save power" and disables D3 idle (EnhancedPowerManagementEnabled and AllowIdleIrpInD3 = 0) on connected USB and HID devices.'
            Apply = {
                $n = 0
                foreach ($d in @(Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue | Where-Object { $_.InstanceId -match '^(USB|HID)\\' })) {
                    $k = "HKLM:\SYSTEM\CurrentControlSet\Enum\$($d.InstanceId)\Device Parameters"
                    if (-not (Test-Path -LiteralPath $k)) { continue }
                    try { Set-Reg $k 'EnhancedPowerManagementEnabled' 0; Set-Reg $k 'AllowIdleIrpInD3' 0; $n++ } catch { }
                }
                $m = 0
                foreach ($pm in @(Get-CimInstance -Namespace root\wmi -ClassName MSPower_DeviceEnable -ErrorAction SilentlyContinue)) {
                    if ($pm.InstanceName -match '^(USB|HID)\\' -and $pm.Enable) {
                        try { Set-CimInstance -InputObject $pm -Property @{ Enable = $false } -ErrorAction Stop; Add-Undo "wmipower|$($pm.InstanceName)" @{ T = 'wmipower'; Instance = $pm.InstanceName }; $m++ } catch { }
                    }
                }
                Log ((T 'Economia de energia desligada em {0} dispositivos USB/HID ({1} opções desmarcadas)' 'Power saving disabled on {0} USB/HID devices ({1} options unchecked)') -f $n, $m) 'OK'
            } }

        # =============================== TEMA (na hora) ===============================
        New-SXItem @{ Id = 'Transparency'; Tab = 'Theme'; Sec = 'theme.win'; Live = $true
            Title = 'Transparência', 'Transparency'
            Desc  = 'Efeito de transparência na barra de tarefas, Iniciar e janelas.', 'Transparency effect on the taskbar, Start and windows.'
            LiveGet = { (Get-RegValue $SXPersonalize 'EnableTransparency') -ne 0 }
            LiveSet = { param($On) Set-RegRaw $SXPersonalize 'EnableTransparency' ([int][bool]$On); [SXNative]::Broadcast('ImmersiveColorSet') } }
        )
    }

    # ------------------------------- leitura de estado (so leitura) -------------------------------
    $GuidRx = '[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}'

    # valor na tomada de uma configuracao do plano ativo. Funciona em qualquer idioma: os dois ultimos 0x... sao AC e DC.
    function Get-PowerAc([string]$Sub, [string]$Setting) {
        $ErrorActionPreference = 'Continue'
        $out = (& powercfg.exe /query scheme_current $Sub $Setting 2>&1 | Out-String)
        $m = [regex]::Matches($out, '0x([0-9a-fA-F]{8})')
        if ($m.Count -lt 2) { return $null }
        return [Convert]::ToInt64($m[$m.Count - 2].Groups[1].Value, 16)
    }

    function Get-AutoPagefileGB {
        $ram = [Math]::Round((Get-CimInstance -ClassName Win32_ComputerSystem).TotalPhysicalMemory / 1GB)
        if ($ram -le 16) { return 32 }
        if ($ram -le 32) { return 24 }
        return 16
    }

    function Get-EthAdapters([switch]$Up) {
        @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { $_.PhysicalMediaType -eq '802.3' -and ((-not $Up) -or $_.Status -eq 'Up') })
    }

    function Get-NicPowerMap {
        @{ '*EEE' = '0'; 'EEE' = '0'; 'AdvancedEEE' = '0'; 'EnableGreenEthernet' = '0'; 'GreenEthernet' = '0'; 'PowerSavingMode' = '0'
           'GigaLite' = '0'; 'AutoDisableGigabit' = '0'; 'EEELinkAdvertisement' = '0'; 'ReduceSpeedOnPowerDown' = '0'; 'SipsEnabled' = '0'
           'ULPMode' = '0'; '*SelectiveSuspend' = '0' }
    }

    function Test-NicKeywords([hashtable]$Map) {
        $eth = @(Get-EthAdapters)
        if ($eth.Count -eq 0) { return 'na' }
        $any = $false
        foreach ($n in $eth) {
            $props = @(Get-NetAdapterAdvancedProperty -Name $n.Name -AllProperties -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName })
            foreach ($kw in $Map.Keys) {
                $p = $props | Where-Object { $_.RegistryKeyword -eq $kw } | Select-Object -First 1
                if (-not $p) { continue }
                $want = [string]$Map[$kw]
                if ($p.ValidRegistryValues -and ($p.ValidRegistryValues -notcontains $want)) { continue }
                $any = $true
                if ((@($p.RegistryValue) -join '') -ne $want) { return $false }
            }
        }
        if (-not $any) { return 'na' }
        return $true
    }

    function Get-SXBrowsers {
        $la = $env:LOCALAPPDATA
        @(
            @{ Id = 'edge'; Name = 'Edge'; Kind = 'chromium'; Proc = 'msedge'; Data = "$la\Microsoft\Edge\User Data" }
            @{ Id = 'chrome'; Name = 'Chrome'; Kind = 'chromium'; Proc = 'chrome'; Data = "$la\Google\Chrome\User Data" }
            @{ Id = 'brave'; Name = 'Brave'; Kind = 'chromium'; Proc = 'brave'; Data = "$la\BraveSoftware\Brave-Browser\User Data" }
            @{ Id = 'firefox'; Name = 'Firefox'; Kind = 'firefox'; Proc = 'firefox'; Data = "$env:APPDATA\Mozilla\Firefox\Profiles"; Cache = "$la\Mozilla\Firefox\Profiles" }
        )
    }

    $SXNeedCache = @{}
    function Test-SXNeed([string]$Need) {
        if (-not $Need) { return $true }
        if ($SXNeedCache.ContainsKey($Need)) { return $SXNeedCache[$Need] }
        $pf = $env:ProgramFiles; $px = ${env:ProgramFiles(x86)}; $la = $env:LOCALAPPDATA
        $paths = switch ($Need) {
            'chrome'  { "$pf\Google\Chrome\Application\chrome.exe", "$px\Google\Chrome\Application\chrome.exe", "$la\Google\Chrome\Application\chrome.exe" }
            'brave'   { "$pf\BraveSoftware\Brave-Browser\Application\brave.exe", "$px\BraveSoftware\Brave-Browser\Application\brave.exe", "$la\BraveSoftware\Brave-Browser\Application\brave.exe" }
            'firefox' { "$pf\Mozilla Firefox\firefox.exe", "$px\Mozilla Firefox\firefox.exe", "$la\Mozilla Firefox\firefox.exe" }
            'office'  { 'HKLM:\SOFTWARE\Microsoft\Office\ClickToRun\Configuration', 'HKLM:\SOFTWARE\Microsoft\Office\16.0\Common\InstallRoot', "$pf\Microsoft Office\root\Office16", "$px\Microsoft Office\root\Office16" }
            default   { @() }
        }
        $ok = $false
        foreach ($p in @($paths)) { if ($p -and (Test-Path -LiteralPath $p)) { $ok = $true; break } }
        switch ($Need) {
            'nvidia'   { $ok = [bool](Get-CimInstance -ClassName Win32_VideoController -ErrorAction SilentlyContinue | Where-Object { $_.Name -match 'NVIDIA' }) }
            'ethernet' { $ok = @(Get-EthAdapters).Count -gt 0 }
            'wifi'     { $ok = [bool](Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { $_.NdisPhysicalMedium -eq 9 -or $_.PhysicalMediaType -match '802\.11' }) }
        }
        $SXNeedCache[$Need] = $ok
        return $ok
    }

    function Get-ItemChoice($Item, $Choices) {
        if (-not $Item.Choices) { return $null }
        if ($Choices -and $Choices.ContainsKey($Item.Id)) { return $Choices[$Item.Id] }
        $d = @($Item.Choices | Where-Object { $_.Default } | Select-Object -First 1)
        if ($d) { return $d[0].Value }
        return $Item.Choices[0].Value
    }

    # 'on' = ja aplicado, 'off' = ainda nao, 'na' = nao se aplica neste PC, '?' = nao da para saber antes de aplicar
    function Get-TweakState($Item, $Choice) {
        try {
            if ($Item.Live) { if (& $Item.LiveGet) { return 'on' } return 'off' }
            if ($Item.Need -and -not (Test-SXNeed $Item.Need)) { return 'na' }
            if ($Item.Test) {
                $r = & $Item.Test
                if ($r -is [array]) { $r = $r[-1] }
                if ($null -eq $r) { return '?' }
                if ($r -is [string]) { if ($r -in 'on', 'off', 'na') { return $r } return '?' }
                if ($r) { return 'on' }
                return 'off'
            }
            $checked = 0
            foreach ($rg in $Item.RegList) {
                $v = Get-RegValue $rg.Path $rg.Name
                $checked++
                if ($null -eq $v) { return 'off' }
                if ($rg.Type -in 'String', 'ExpandString') { if ([string]$v -ne [string]$rg.Value) { return 'off' } }
                elseif ([int64]$v -ne [int64]$rg.Value) { return 'off' }
            }
            foreach ($s in $Item.Svc) {
                $st = Get-RegValue "HKLM:\SYSTEM\CurrentControlSet\Services\$s" 'Start'
                if ($null -eq $st) { continue }
                $checked++
                if ($st -ne 4) { return 'off' }
            }
            foreach ($t in $Item.Tasks) {
                $tp, $tn = $t -split '\|', 2
                $found = if ($tp -eq '*') { @(Get-ScheduledTask -TaskName $tn -ErrorAction SilentlyContinue) } else { @(Get-ScheduledTask -TaskPath $tp -TaskName $tn -ErrorAction SilentlyContinue) }
                foreach ($x in $found) { $checked++; if ([string]$x.State -ne 'Disabled') { return 'off' } }
            }
            if ($checked -eq 0) { if ($Item.Svc.Count -or $Item.Tasks.Count) { return 'na' } return '?' }
            return 'on'
        } catch { return '?' }
    }

    # ------------------------------- apps (winget) -------------------------------
    $SXAppCats = [ordered]@{
        'driver'  = 'Placa de vídeo', 'Graphics card'
        'browser' = 'Navegadores', 'Browsers'
        'games'   = 'Jogos e chat', 'Games and chat'
        'media'   = 'Gravação e mídia', 'Recording and media'
        'monitor' = 'Monitoramento e ajuste', 'Monitoring and tuning'
        'utils'   = 'Utilitários', 'Utilities'
        'libs'    = 'Bibliotecas', 'Libraries'
    }

    function Get-SXApps {
        $vc = @(foreach ($v in '2005', '2008', '2010', '2012', '2013', '2015+') {
            foreach ($a in 'x86', 'x64') { @{ Id = "Microsoft.VCRedist.$v.$a"; Source = 'winget'; Name = ('Visual C++ {0} {1}' -f $v.Replace('2015+', '2015-2022'), $a) } }
        })
        $ffId = if ($SXLang -eq 'en') { 'Mozilla.Firefox' } else { 'Mozilla.Firefox.pt-BR' }
        @(
            @{ Id = 'NvidiaApp'; Cat = 'driver'; Name = 'NVIDIA App'; Match = '^NVIDIA App'
               Desc = 'Driver, configurações e gravação da NVIDIA, pela Microsoft Store.', 'NVIDIA driver, settings and recording, from the Microsoft Store.'
               Pkgs = @(@{ Id = 'XP8CLZL93F5Z4P'; Source = 'msstore'; Name = 'NVIDIA App' }) }
            @{ Id = 'NvCleanstall'; Cat = 'driver'; Name = 'NVCleanstall'; Match = 'NVCleanstall'
               Desc = 'Instala só o driver NVIDIA, sem telemetria nem extras.', 'Installs only the NVIDIA driver, without telemetry or extras.'
               Pkgs = @(@{ Id = 'TechPowerUp.NVCleanstall'; Source = 'winget'; Name = 'NVCleanstall' }) }
            @{ Id = 'Npi'; Cat = 'driver'; Name = 'NVIDIA Profile Inspector'; Match = 'Profile Inspector'
               Desc = 'Configurações avançadas dos perfis do driver NVIDIA.', 'Advanced NVIDIA driver profile settings.'
               Pkgs = @(@{ Id = 'Orbmu2k.nvidiaProfileInspector'; Source = 'winget'; Name = 'NVIDIA Profile Inspector'; Portable = 'nvidiaProfileInspector.exe' }) }
            @{ Id = 'Ddu'; Cat = 'driver'; Name = 'Display Driver Uninstaller (DDU)'; Match = 'Display Driver Uninstaller'; Paths = "$env:SystemDrive\DDU\Display Driver Uninstaller.exe"
               Desc = 'Remove drivers de vídeo por completo. Instala em C:\DDU.', 'Fully removes graphics drivers. Installs to C:\DDU.'
               Pkgs = @(@{ Id = 'Wagnardsoft.DisplayDriverUninstaller'; Source = 'winget'; Name = 'DDU'; Location = "$env:SystemDrive\DDU" }) }
            @{ Id = 'Brave'; Cat = 'browser'; Name = 'Brave'; Match = '^Brave'
               Desc = 'Navegador com bloqueador de anúncios.', 'Browser with built-in ad blocker.'
               Pkgs = @(@{ Id = 'Brave.Brave'; Source = 'winget'; Name = 'Brave' }) }
            @{ Id = 'Firefox'; Cat = 'browser'; Name = 'Firefox'; Match = 'Mozilla Firefox'
               Desc = 'Navegador da Mozilla, independente do Chromium.', 'Mozilla browser, independent from Chromium.'
               Pkgs = @(@{ Id = $ffId; Source = 'winget'; Name = 'Firefox' }) }
            @{ Id = 'Chrome'; Cat = 'browser'; Name = 'Google Chrome'; Match = '^Google Chrome$'
               Desc = 'Navegador do Google.', 'Google browser.'
               Pkgs = @(@{ Id = 'Google.Chrome'; Source = 'winget'; Name = 'Google Chrome' }) }
            @{ Id = 'Steam'; Cat = 'games'; Name = 'Steam'; Match = '^Steam$'
               Desc = 'Loja e biblioteca de jogos da Valve.', 'Valve game store and library.'
               Pkgs = @(@{ Id = 'Valve.Steam'; Source = 'winget'; Name = 'Steam' }) }
            @{ Id = 'Epic'; Cat = 'games'; Name = 'Epic Games Launcher'; Match = 'Epic Games Launcher'
               Desc = 'Fortnite e jogos grátis da semana.', 'Fortnite and weekly free games.'
               Pkgs = @(@{ Id = 'EpicGames.EpicGamesLauncher'; Source = 'winget'; Name = 'Epic Games Launcher' }) }
            @{ Id = 'EaApp'; Cat = 'games'; Name = 'EA app'; Match = '^EA app$|^EA$'
               Desc = 'Jogos da EA e EA Play.', 'EA games and EA Play.'
               Pkgs = @(@{ Id = 'ElectronicArts.EADesktop'; Source = 'winget'; Name = 'EA app' }) }
            @{ Id = 'Ubisoft'; Cat = 'games'; Name = 'Ubisoft Connect'; Match = 'Ubisoft Connect'
               Desc = 'Jogos da Ubisoft.', 'Ubisoft games.'
               Pkgs = @(@{ Id = 'Ubisoft.Connect'; Source = 'winget'; Name = 'Ubisoft Connect' }) }
            @{ Id = 'Discord'; Cat = 'games'; Name = 'Discord'; Match = '^Discord$'
               Desc = 'Voz e chat.', 'Voice and chat.'
               Pkgs = @(@{ Id = 'Discord.Discord'; Source = 'winget'; Name = 'Discord' }) }
            @{ Id = 'Obs'; Cat = 'media'; Name = 'OBS Studio'; Match = '^OBS Studio'
               Desc = 'Gravação e live com NVENC/AMF.', 'Recording and streaming with NVENC/AMF.'
               Pkgs = @(@{ Id = 'OBSProject.OBSStudio'; Source = 'winget'; Name = 'OBS Studio' }) }
            @{ Id = 'Vlc'; Cat = 'media'; Name = 'VLC'; Match = 'VLC media player'
               Desc = 'Abre qualquer vídeo e áudio.', 'Plays any video and audio.'
               Pkgs = @(@{ Id = 'VideoLAN.VLC'; Source = 'winget'; Name = 'VLC' }) }
            @{ Id = 'Afterburner'; Cat = 'monitor'; Name = 'MSI Afterburner + RTSS'; Match = 'MSI Afterburner', 'RivaTuner'
               Desc = 'Overlay de FPS, limitador de quadros e curva da GPU.', 'FPS overlay, frame limiter and GPU curve.'
               Pkgs = @(@{ Id = 'Guru3D.Afterburner'; Source = 'winget'; Name = 'MSI Afterburner' }, @{ Id = 'Guru3D.RTSS'; Source = 'winget'; Name = 'RivaTuner Statistics Server' }) }
            @{ Id = 'QuickCpu'; Cat = 'monitor'; Name = 'Quick CPU'; Match = 'Quick ?CPU'
               Desc = 'Ajuste de energia e núcleos da CPU.', 'CPU power and core tuning.'
               Pkgs = @(@{ Id = 'CoderBag.QuickCPUx64'; Source = 'winget'; Name = 'Quick CPU' }) }
            @{ Id = 'HwInfo'; Cat = 'monitor'; Name = 'HWiNFO'; Match = 'HWiNFO'
               Desc = 'Sensores, temperaturas e detalhes de todo o hardware.', 'Sensors, temperatures and details of all hardware.'
               Pkgs = @(@{ Id = 'REALiX.HWiNFO'; Source = 'winget'; Name = 'HWiNFO' }) }
            @{ Id = 'SevenZip'; Cat = 'utils'; Name = '7-Zip'; Match = '^7-Zip'
               Desc = 'Compactador gratuito e leve.', 'Free, lightweight archiver.'
               Pkgs = @(@{ Id = '7zip.7zip'; Source = 'winget'; Name = '7-Zip' }) }
            @{ Id = 'WinRar'; Cat = 'utils'; Name = 'WinRAR'; Match = '^WinRAR'
               Desc = 'Compactador RAR (versão de avaliação).', 'RAR archiver (trial version).'
               Pkgs = @(@{ Id = 'RARLab.WinRAR'; Source = 'winget'; Name = 'WinRAR' }) }
            @{ Id = 'Windhawk'; Cat = 'utils'; Name = 'Windhawk'; Match = '^Windhawk'
               Desc = 'Mods para o Windows: barra de tarefas, Iniciar e mais.', 'Windows mods: taskbar, Start and more.'
               Pkgs = @(@{ Id = 'RamenSoftware.Windhawk'; Source = 'winget'; Name = 'Windhawk' }) }
            @{ Id = 'FileZilla'; Cat = 'utils'; Name = 'FileZilla'; Match = '^FileZilla'; Url = 'https://filezilla-project.org/download.php?show_all=1'
               Desc = 'Cliente FTP. Abre a página oficial de download.', 'FTP client. Opens the official download page.' }
            @{ Id = 'VcRedist'; Cat = 'libs'; Name = 'Visual C++ 2005-2022 (x86 + x64)'
               Match = '2005 Redistributable$', '2005 Redistributable \(x64\)', '2008 Redistributable - x86', '2008 Redistributable - x64', '2010\s+x86 Redistributable', '2010\s+x64 Redistributable',
                       '2012 Redistributable \(x86\)', '2012 Redistributable \(x64\)', '2013 Redistributable \(x86\)', '2013 Redistributable \(x64\)', '(2015-20\d\d|v14) Redistributable \(x86\)', '(2015-20\d\d|v14) Redistributable \(x64\)'
               Desc = 'Os 12 pacotes oficiais da Microsoft (2005 a 2022, x86 e x64).', 'The 12 official Microsoft packages (2005 to 2022, x86 and x64).'
               Pkgs = $vc }
        )
    }

    # nomes de programas instalados (Painel de Controle), para saber o que ja esta no PC
    function Get-InstalledNames {
        $roots = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall', 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall'
        $names = New-Object System.Collections.Generic.List[string]
        foreach ($r in $roots) {
            foreach ($k in @(Get-ChildItem -LiteralPath $r -ErrorAction SilentlyContinue)) {
                $n = $k.GetValue('DisplayName')
                if ($n) { $names.Add([string]$n) }
            }
        }
        return $names.ToArray()
    }

    # 'yes' = instalado, 'part' = parte dos pacotes, 'no' = nao instalado
    function Get-AppInstallState($App, [string[]]$Names) {
        foreach ($p in @($App.Paths)) { if ($p -and (Test-Path -LiteralPath $p)) { return 'yes' } }
        $rx = @($App.Match | Where-Object { $_ })
        if ($rx.Count -eq 0) { return 'no' }
        $hit = 0
        foreach ($m in $rx) { if ($Names | Where-Object { $_ -match $m } | Select-Object -First 1) { $hit++ } }
        if ($hit -eq $rx.Count) { return 'yes' }
        if ($hit -gt 0) { return 'part' }
        return 'no'
    }

    # ------------------------------- apps da Microsoft Store (remover) -------------------------------
    # Rec = entra na remocao recomendada. Itens com * sao padroes (-like).
    function Get-SXRemovables {
        @(
            @{ Name = 'Microsoft.BingNews'; Label = 'Notícias', 'News'; Grp = 'ms'; Rec = $true }
            @{ Name = 'Microsoft.BingWeather'; Label = 'Clima', 'Weather'; Grp = 'ms'; Rec = $true }
            @{ Name = 'Microsoft.BingSearch'; Label = 'Pesquisa do Bing', 'Bing Search'; Grp = 'ms'; Rec = $true }
            @{ Name = 'Clipchamp.Clipchamp'; Label = 'Clipchamp', 'Clipchamp'; Grp = 'ms'; Rec = $true }
            @{ Name = 'Microsoft.MicrosoftSolitaireCollection'; Label = 'Solitaire', 'Solitaire'; Grp = 'ms'; Rec = $true }
            @{ Name = 'Microsoft.WindowsFeedbackHub'; Label = 'Hub de Comentários', 'Feedback Hub'; Grp = 'ms'; Rec = $true }
            @{ Name = 'Microsoft.GetHelp'; Label = 'Obter Ajuda', 'Get Help'; Grp = 'ms'; Rec = $true }
            @{ Name = 'Microsoft.Getstarted'; Label = 'Dicas', 'Tips'; Grp = 'ms'; Rec = $true }
            @{ Name = 'Microsoft.Windows.DevHome'; Label = 'Dev Home', 'Dev Home'; Grp = 'ms'; Rec = $true }
            @{ Name = 'Microsoft.Copilot'; Label = 'Copilot', 'Copilot'; Grp = 'ms'; Rec = $true }
            @{ Name = 'Microsoft.MicrosoftOfficeHub'; Label = 'Microsoft 365 (atalho do Office)', 'Microsoft 365 (Office hub)'; Grp = 'ms'; Rec = $true }
            @{ Name = 'Microsoft.OutlookForWindows'; Label = 'Outlook (novo)', 'Outlook (new)'; Grp = 'ms'; Rec = $true }
            @{ Name = 'Microsoft.PowerAutomateDesktop'; Label = 'Power Automate', 'Power Automate'; Grp = 'ms'; Rec = $true }
            @{ Name = 'MicrosoftCorporationII.MicrosoftFamily'; Label = 'Microsoft Family', 'Microsoft Family'; Grp = 'ms'; Rec = $true }
            @{ Name = 'Microsoft.WindowsMaps'; Label = 'Mapas', 'Maps'; Grp = 'ms'; Rec = $true }
            @{ Name = 'Microsoft.People'; Label = 'Pessoas', 'People'; Grp = 'ms'; Rec = $true }
            @{ Name = 'Microsoft.549981C3F5F10'; Label = 'Cortana', 'Cortana'; Grp = 'ms'; Rec = $true }
            @{ Name = 'MSTeams'; Label = 'Teams (pessoal)', 'Teams (personal)'; Grp = 'ms'; Rec = $true }
            @{ Name = 'MicrosoftTeams'; Label = 'Teams (antigo)', 'Teams (old)'; Grp = 'ms'; Rec = $true }
            @{ Name = 'MicrosoftWindows.Client.WebExperience'; Label = 'Widgets', 'Widgets'; Grp = 'ms'; Rec = $true }
            @{ Name = 'Microsoft.WindowsCommunicationsApps'; Label = 'Email e Calendário (descontinuado)', 'Mail and Calendar (retired)'; Grp = 'ms'; Rec = $true }
            @{ Name = 'Microsoft.SkypeApp'; Label = 'Skype (descontinuado)', 'Skype (retired)'; Grp = 'ms'; Rec = $true }
            @{ Name = 'Microsoft.MixedReality.Portal'; Label = 'Portal de Realidade Misturada', 'Mixed Reality Portal'; Grp = 'ms'; Rec = $true }
            @{ Name = 'Microsoft.Microsoft3DViewer'; Label = 'Visualizador 3D', '3D Viewer'; Grp = 'ms'; Rec = $true }
            @{ Name = 'Microsoft.YourPhone'; Label = 'Vincular ao Celular', 'Phone Link'; Grp = 'ms' }
            @{ Name = 'Microsoft.Todos'; Label = 'Microsoft To Do', 'Microsoft To Do'; Grp = 'ms' }
            @{ Name = 'Microsoft.MicrosoftStickyNotes'; Label = 'Notas Autoadesivas', 'Sticky Notes'; Grp = 'ms' }
            @{ Name = 'MicrosoftCorporationII.QuickAssist'; Label = 'Assistência Rápida', 'Quick Assist'; Grp = 'ms' }
            @{ Name = 'Microsoft.ZuneMusic'; Label = 'Media Player', 'Media Player'; Grp = 'ms' }
            @{ Name = 'Microsoft.ZuneVideo'; Label = 'Filmes e TV', 'Movies & TV'; Grp = 'ms' }
            @{ Name = 'Microsoft.WindowsSoundRecorder'; Label = 'Gravador de Som', 'Sound Recorder'; Grp = 'ms' }
            @{ Name = 'Microsoft.WindowsAlarms'; Label = 'Relógio', 'Clock'; Grp = 'ms' }
            @{ Name = 'Microsoft.WindowsCamera'; Label = 'Câmera', 'Camera'; Grp = 'ms' }
            @{ Name = 'Microsoft.Office.OneNote'; Label = 'OneNote (app da Store)', 'OneNote (Store app)'; Grp = 'ms' }
            @{ Name = 'Microsoft.GamingApp'; Label = 'Xbox (app)', 'Xbox (app)'; Grp = 'xbox' }
            @{ Name = 'Microsoft.XboxGamingOverlay'; Label = 'Xbox Game Bar', 'Xbox Game Bar'; Grp = 'xbox' }
            @{ Name = 'Microsoft.XboxGameOverlay'; Label = 'Xbox Game Overlay', 'Xbox Game Overlay'; Grp = 'xbox' }
            @{ Name = 'Microsoft.XboxSpeechToTextOverlay'; Label = 'Xbox Fala para Texto', 'Xbox Speech to Text'; Grp = 'xbox' }
            @{ Name = 'king.com.*'; Label = 'Candy Crush e jogos da King', 'Candy Crush and King games'; Grp = 'third'; Rec = $true }
            @{ Name = '*Spotify*'; Label = 'Spotify'; Grp = 'third' }
            @{ Name = '*TikTok*'; Label = 'TikTok'; Grp = 'third' }
            @{ Name = '*Instagram*'; Label = 'Instagram'; Grp = 'third' }
            @{ Name = 'Facebook.Facebook*'; Label = 'Facebook'; Grp = 'third' }
            @{ Name = '*WhatsApp*'; Label = 'WhatsApp'; Grp = 'third' }
            @{ Name = 'Disney.*'; Label = 'Disney+'; Grp = 'third' }
            @{ Name = '*PrimeVideo*'; Label = 'Prime Video'; Grp = 'third' }
            @{ Name = '*Netflix*'; Label = 'Netflix'; Grp = 'third' }
            @{ Name = '*LinkedIn*'; Label = 'LinkedIn'; Grp = 'third' }
        )
    }

    # ------------------------------- limpeza -------------------------------
    # All = entra no "Limpar tudo" (so o que e seguro: nada de historico, cookies, sessao ou senhas)
    function Get-ChromiumProfiles([string]$UserData) {
        if (-not (Test-Path -LiteralPath $UserData)) { return @() }
        @(Get-ChildItem -LiteralPath $UserData -Directory -Force -ErrorAction SilentlyContinue | Where-Object { $_.Name -eq 'Default' -or $_.Name -like 'Profile *' -or $_.Name -eq 'Guest Profile' } | ForEach-Object { $_.FullName })
    }

    function Get-BrowserTargets([string]$Kind, [string[]]$Browsers) {
        $out = New-Object System.Collections.Generic.List[string]
        foreach ($b in (Get-SXBrowsers | Where-Object { $Browsers -contains $_.Id })) {
            if ($b.Kind -eq 'chromium') {
                if ($Kind -eq 'cache') { foreach ($d in 'ShaderCache', 'GrShaderCache', 'GraphiteDawnCache') { $out.Add((Join-Path $b.Data $d)) } }
                foreach ($p in (Get-ChromiumProfiles $b.Data)) {
                    $rel = switch ($Kind) {
                        'cache'   { 'Cache', 'Code Cache', 'GPUCache', 'DawnGraphiteCache', 'DawnWebGPUCache', 'Service Worker\CacheStorage', 'Service Worker\ScriptCache' }
                        'cookies' { 'Network\Cookies', 'Network\Cookies-journal', 'Cookies', 'Cookies-journal' }
                        'history' { 'History', 'History-journal', 'Visited Links', 'Top Sites', 'Top Sites-journal', 'Shortcuts', 'Shortcuts-journal', 'Network Action Predictor', 'Network Action Predictor-journal' }
                        'session' { 'Sessions', 'Current Session', 'Current Tabs', 'Last Session', 'Last Tabs' }
                    }
                    foreach ($r in $rel) { $out.Add((Join-Path $p $r)) }
                }
            } else {
                if ($Kind -eq 'cache' -and (Test-Path -LiteralPath $b.Cache)) {
                    foreach ($p in @(Get-ChildItem -LiteralPath $b.Cache -Directory -ErrorAction SilentlyContinue)) {
                        foreach ($r in 'cache2', 'startupCache', 'thumbnails', 'jumpListCache') { $out.Add((Join-Path $p.FullName $r)) }
                    }
                }
                if (Test-Path -LiteralPath $b.Data) {
                    foreach ($p in @(Get-ChildItem -LiteralPath $b.Data -Directory -ErrorAction SilentlyContinue)) {
                        $rel = switch ($Kind) {
                            'cookies' { 'cookies.sqlite', 'cookies.sqlite-wal', 'cookies.sqlite-shm' }
                            'session' { 'sessionstore.jsonlz4', 'sessionstore-backups' }
                            default   { @() }
                        }
                        foreach ($r in $rel) { $out.Add((Join-Path $p.FullName $r)) }
                    }
                }
            }
        }
        return $out.ToArray()
    }

    function Get-SXCleanCats {
        $la = $env:LOCALAPPDATA; $ll = Join-Path $env:USERPROFILE 'AppData\LocalLow'
        @(
            @{ Id = 'Temp'; Grp = 'win'; All = $true; Title = 'Arquivos temporários', 'Temporary files'
               Desc = 'Temp do usuário e do Windows. Arquivos em uso ficam.', 'User and Windows Temp. Files in use are kept.'
               Paths = @($env:TEMP, "$env:WINDIR\Temp") }
            @{ Id = 'Recycle'; Grp = 'win'; All = $true; Kind = 'recycle'; Title = 'Lixeira', 'Recycle Bin'
               Desc = 'Esvazia a Lixeira de todos os discos.', 'Empties the Recycle Bin on all drives.' }
            @{ Id = 'WuCache'; Grp = 'win'; All = $true; Kind = 'wu'; Title = 'Downloads do Windows Update', 'Windows Update downloads'
               Desc = 'Instaladores de atualizações já aplicadas.', 'Installers of updates already applied.'
               Paths = @("$env:WINDIR\SoftwareDistribution\Download") }
            @{ Id = 'DeliveryOpt'; Grp = 'win'; All = $true; Kind = 'do'; Title = 'Otimização de Entrega', 'Delivery Optimization'
               Desc = 'Cache de atualizações compartilhadas.', 'Shared updates cache.'
               Paths = @("$env:WINDIR\ServiceProfiles\NetworkService\AppData\Local\Microsoft\Windows\DeliveryOptimization\Cache") }
            @{ Id = 'Prefetch'; Grp = 'win'; All = $true; Title = 'Prefetch', 'Prefetch'
               Desc = 'Arquivos de pré-carregamento de programas. O Windows recria sozinho.', 'Program preload files. Windows rebuilds them on its own.'
               Paths = @("$env:WINDIR\Prefetch") }
            @{ Id = 'Shaders'; Grp = 'win'; All = $true; Title = 'Cache de shaders', 'Shader cache'
               Desc = 'DirectX, NVIDIA e AMD. Os jogos recompilam os shaders na próxima abertura.', 'DirectX, NVIDIA and AMD. Games recompile shaders on next launch.'
               Paths = @("$la\D3DSCache", "$la\NVIDIA\DXCache", "$la\NVIDIA\GLCache", "$ll\NVIDIA\PerDriverVersion\DXCache", "$ll\NVIDIA\PerDriverVersion\GLCache",
                         "$env:ProgramData\NVIDIA Corporation\NV_Cache", "$la\AMD\DxCache", "$la\AMD\DxcCache", "$la\AMD\GLCache", "$la\AMD\VkCache") }
            @{ Id = 'Thumbs'; Grp = 'win'; All = $true; Title = 'Miniaturas', 'Thumbnails'
               Desc = 'Cache de miniaturas do Explorador. Recriado sozinho.', 'Explorer thumbnail cache. Rebuilt automatically.'
               Paths = @(@(Get-ChildItem -LiteralPath "$la\Microsoft\Windows\Explorer" -Filter 'thumbcache_*.db' -File -Force -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName }) + @(Get-ChildItem -LiteralPath "$la\Microsoft\Windows\Explorer" -Filter 'iconcache_*.db' -File -Force -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName })) }
            @{ Id = 'ErrorReports'; Grp = 'win'; All = $true; Title = 'Relatórios de erro', 'Error reports'
               Desc = 'Relatórios de travamento já enviados ou na fila.', 'Crash reports already sent or queued.'
               Paths = @("$env:ProgramData\Microsoft\Windows\WER\ReportArchive", "$env:ProgramData\Microsoft\Windows\WER\ReportQueue", "$env:ProgramData\Microsoft\Windows\WER\Temp", "$la\Microsoft\Windows\WER") }
            @{ Id = 'Dumps'; Grp = 'win'; All = $true; Title = 'Despejos de memória', 'Memory dumps'
               Desc = 'Arquivos de tela azul e de apps que travaram.', 'Blue screen and app crash files.'
               Paths = @("$env:WINDIR\Minidump", "$env:WINDIR\MEMORY.DMP", "$la\CrashDumps", "$env:WINDIR\LiveKernelReports") }
            @{ Id = 'Logs'; Grp = 'win'; All = $true; Title = 'Logs do sistema', 'System logs'
               Desc = 'Logs de instalação e manutenção do Windows. Logs em uso ficam.', 'Windows setup and maintenance logs. Logs in use are kept.'
               Paths = @("$env:WINDIR\Logs\CBS", "$env:WINDIR\Logs\DISM", "$env:WINDIR\Logs\NetSetup", "$env:WINDIR\Logs\SIH", "$env:WINDIR\Logs\WindowsUpdate", "$env:WINDIR\Logs\waasmedic", "$env:WINDIR\Panther\UnattendGC") }
            @{ Id = 'Components'; Grp = 'win'; All = $true; Kind = 'components'; Title = 'Componentes antigos do Windows', 'Old Windows components'
               Desc = 'DISM: remove versões substituídas por atualizações. Leva alguns minutos.', 'DISM: removes versions superseded by updates. Takes a few minutes.' }
            @{ Id = 'OldDrivers'; Grp = 'win'; All = $false; Kind = 'drivers'; Title = 'Drivers antigos', 'Old drivers'
               Desc = 'Versões antigas de drivers guardadas no DriverStore. Drivers em uso nunca saem; depois disso não dá para "Reverter driver".', 'Old driver versions kept in the DriverStore. Drivers in use never go; afterwards "Roll back driver" is not possible.' }
            @{ Id = 'WindowsOld'; Grp = 'win'; All = $false; Kind = 'winold'; Title = 'Windows.old e arquivos de upgrade', 'Windows.old and upgrade files'
               Desc = 'Instalação anterior do Windows. Depois de apagar, não dá para voltar à versão anterior.', 'Previous Windows installation. Once deleted, you cannot go back to the previous version.'
               Paths = @("$env:SystemDrive\Windows.old", "$env:SystemDrive\`$WINDOWS.~BT", "$env:SystemDrive\`$WINDOWS.~WS") }
            @{ Id = 'BrCache'; Grp = 'browser'; All = $true; Kind = 'browser'; Sub = 'cache'; Title = 'Cache dos navegadores', 'Browser cache'
               Desc = 'Imagens e arquivos de sites. Você continua logado em tudo.', 'Site images and files. You stay signed in everywhere.' }
            @{ Id = 'BrCookies'; Grp = 'browser'; All = $false; Kind = 'browser'; Sub = 'cookies'; Title = 'Cookies', 'Cookies'
               Desc = 'Sai da conta em todos os sites.', 'Signs you out of every site.' }
            @{ Id = 'BrHistory'; Grp = 'browser'; All = $false; Kind = 'browser'; Sub = 'history'; Title = 'Histórico', 'History'
               Desc = 'Sites visitados e sugestões da barra de endereço. Favoritos e senhas ficam (no Firefox, o histórico também fica).', 'Visited sites and address bar suggestions. Bookmarks and passwords stay (in Firefox, history stays too).' }
            @{ Id = 'BrSession'; Grp = 'browser'; All = $false; Kind = 'browser'; Sub = 'session'; Title = 'Sessão', 'Session'
               Desc = 'Abas abertas da última vez (não reabrem).', 'Tabs from last time (they will not reopen).' }
        )
    }

    # ------------------------------- cor e wallpaper -------------------------------
    # Hue -1 = grafite (quase sem cor)
    function Get-SXHueRgb([int]$Hue, [double]$S, [double]$V) {
        if ($Hue -lt 0) { return [SXColor]::HsvToRgb(215, $S * 0.10, $V) }
        return [SXColor]::HsvToRgb($Hue, $S, $V)
    }
    function ConvertTo-Hex($Rgb) { '#{0:X2}{1:X2}{2:X2}' -f [int]$Rgb[0], [int]$Rgb[1], [int]$Rgb[2] }
    function Get-SXAccentHex([int]$Hue) {
        @{
            Accent      = ConvertTo-Hex (Get-SXHueRgb $Hue 0.55 0.79)
            AccentHover = ConvertTo-Hex (Get-SXHueRgb $Hue 0.47 0.86)
            AccentSoft  = ConvertTo-Hex (Get-SXHueRgb $Hue 0.50 0.17)
            AccentText  = ConvertTo-Hex (Get-SXHueRgb $Hue 0.60 0.08)
        }
    }

    function New-SXWallpaper {
        param([string]$Path, [int]$W = 3840, [int]$H = 2160, [int]$Hue = 190, [string]$Style = 'Rings', [switch]$NoSignature)
        Add-Type -AssemblyName System.Drawing
        $k = $H / 2160.0
        $px = { param($v) [single][Math]::Max(1.0, $v * $k) }
        $C = { param($a, $rgb) [System.Drawing.Color]::FromArgb([int][Math]::Max(0, [Math]::Min(255, $a)), [int]$rgb[0], [int]$rgb[1], [int]$rgb[2]) }
        $glow = Get-SXHueRgb $Hue 0.62 0.78
        $core = Get-SXHueRgb $Hue 0.30 0.96
        $line = Get-SXHueRgb $Hue 0.52 0.84
        $soft = Get-SXHueRgb $Hue 0.58 0.70
        $neutral = [int[]](200, 206, 214)
        $hue2 = if ($Hue -lt 0) { -1 } else { ($Hue + 38) % 360 }
        $bmp = New-Object System.Drawing.Bitmap $W, $H
        switch ($Style) {
            'Aurora'  { [SXColor]::PaintAurora($bmp, 2112, $glow, (Get-SXHueRgb $hue2 0.55 0.82)) }
            'Waves'   { [SXColor]::PaintBackground($bmp, $W * 0.5, $H * 1.0, $H * 1.15, 2112, $glow, $core, 0) }
            'Hex'     { [SXColor]::PaintBackground($bmp, $W * 0.76, $H * 0.30, $H * 0.95, 2112, $glow, $core, 0.08) }
            'Minimal' { [SXColor]::PaintBackground($bmp, $W * 0.68, $H * 0.58, $H * 1.10, 2112, $glow, $core, 0) }
            default   { [SXColor]::PaintBackground($bmp, $W * 0.72, $H * 0.62, $H * 0.95, 2112, $glow, $core, 0.06) }
        }
        $g = [System.Drawing.Graphics]::FromImage($bmp)
        $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
        $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
        $g.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality
        $rnd = New-Object System.Random 2112
        switch ($Style) {
            'Waves' {
                for ($i = 0; $i -lt 16; $i++) {
                    $pts = New-Object System.Collections.Generic.List[System.Drawing.PointF]
                    $base = $H * (0.50 + $i * 0.022)
                    $amp = $H * 0.07 * (1 - $i / 22.0)
                    $ph = $i * 0.42
                    for ($s = 0; $s -le 48; $s++) {
                        $x = $W * $s / 48.0
                        $y = $base + $amp * [Math]::Sin(($s / 48.0) * [Math]::PI * 2.2 + $ph) + $amp * 0.35 * [Math]::Sin(($s / 48.0) * [Math]::PI * 5.1 + $ph * 1.7)
                        $pts.Add((New-Object System.Drawing.PointF ([single]$x), ([single]$y)))
                    }
                    if ($i % 5 -eq 2) { $pen = New-Object System.Drawing.Pen ((& $C 120 $line), (& $px 2.6)) }
                    else { $pen = New-Object System.Drawing.Pen ((& $C (8 + $i) $neutral), (& $px 1.6)) }
                    $g.DrawCurve($pen, $pts.ToArray(), [single]0.5)
                    $pen.Dispose()
                }
            }
            'Hex' {
                $hr = $H * 0.058
                $cx0 = $W * 0.76; $cy0 = $H * 0.30
                $dx = $hr * 1.5; $dy = $hr * [Math]::Sqrt(3)
                $cols = [int][Math]::Ceiling($W / $dx) + 2
                $rows = [int][Math]::Ceiling($H / $dy) + 2
                for ($col = -1; $col -lt $cols; $col++) {
                    for ($row = -1; $row -lt $rows; $row++) {
                        $cx = $col * $dx
                        $cy = $row * $dy + $(if ($col % 2) { $dy / 2 } else { 0 })
                        $d = [Math]::Sqrt(($cx - $cx0) * ($cx - $cx0) + ($cy - $cy0) * ($cy - $cy0)) / $H
                        $a = [int](36 * [Math]::Exp(-$d * $d * 2.4))
                        if ($a -lt 1) { continue }
                        $poly = New-Object 'System.Drawing.PointF[]' 6
                        for ($j = 0; $j -lt 6; $j++) {
                            $ang = [Math]::PI / 3 * $j
                            $poly[$j] = New-Object System.Drawing.PointF ([single]($cx + $hr * 0.94 * [Math]::Cos($ang))), ([single]($cy + $hr * 0.94 * [Math]::Sin($ang)))
                        }
                        $hot = ($rnd.NextDouble() -lt 0.07) -and ($d -lt 0.55)
                        if ($hot) {
                            $br = New-Object System.Drawing.SolidBrush (& $C 22 $soft)
                            $g.FillPolygon($br, $poly); $br.Dispose()
                            $pen = New-Object System.Drawing.Pen ((& $C 150 $line), (& $px 2.2))
                        } else { $pen = New-Object System.Drawing.Pen ((& $C $a $neutral), (& $px 1.4)) }
                        $g.DrawPolygon($pen, $poly)
                        $pen.Dispose()
                    }
                }
            }
            'Aurora' {
                for ($i = 0; $i -lt 140; $i++) {
                    $x = $rnd.NextDouble() * $W; $y = $rnd.NextDouble() * $H * 0.45
                    $sz = (& $px (1.2 + $rnd.NextDouble() * 2.2))
                    $br = New-Object System.Drawing.SolidBrush (& $C (25 + $rnd.Next(0, 70)) $neutral)
                    $g.FillEllipse($br, [single]$x, [single]$y, $sz, $sz); $br.Dispose()
                }
            }
            'Minimal' {
                $rr = $H * 0.36
                $pen = New-Object System.Drawing.Pen ((& $C 16 $neutral), (& $px 1.6))
                $g.DrawEllipse($pen, [single]($W * 0.68 - $rr), [single]($H * 0.58 - $rr), [single](2 * $rr), [single](2 * $rr))
                $pen.Dispose()
                $rect = New-Object System.Drawing.RectangleF ([single]($W * 0.68 - $rr)), ([single]($H * 0.58 - $rr)), ([single](2 * $rr)), ([single](2 * $rr))
                $pen = New-Object System.Drawing.Pen ((& $C 150 $line), (& $px 3))
                $pen.StartCap = 'Round'; $pen.EndCap = 'Round'
                $g.DrawArc($pen, $rect, [single]200, [single]70)
                $pen.Dispose()
            }
            default {
                $ox = $W * 0.72; $oy = $H * 0.62
                for ($i = 0; $i -lt 18; $i++) {
                    $rr = $H * 0.14 * [Math]::Pow(1.155, $i)
                    $pen = New-Object System.Drawing.Pen ((& $C ([Math]::Max(4, 22 - $i)) $neutral), (& $px 1.8))
                    $g.DrawEllipse($pen, [single]($ox - $rr), [single]($oy - $rr), [single](2 * $rr), [single](2 * $rr))
                    $pen.Dispose()
                }
                foreach ($kk in 2, 4, 7, 11) {
                    $rr = $H * 0.14 * [Math]::Pow(1.155, $kk)
                    $start = [single]($rnd.Next(180, 330)); $sweep = [single]($rnd.Next(38, 96))
                    $rect = New-Object System.Drawing.RectangleF ([single]($ox - $rr)), ([single]($oy - $rr)), ([single](2 * $rr)), ([single](2 * $rr))
                    $sp = New-Object System.Drawing.Pen ((& $C 18 $soft), (& $px 14)); $sp.StartCap = 'Round'; $sp.EndCap = 'Round'
                    $lp = New-Object System.Drawing.Pen ((& $C 150 $line), (& $px 3)); $lp.StartCap = 'Round'; $lp.EndCap = 'Round'
                    $g.DrawArc($sp, $rect, $start, $sweep); $g.DrawArc($lp, $rect, $start, $sweep)
                    $sp.Dispose(); $lp.Dispose()
                }
                $hair = New-Object System.Drawing.Pen ((& $C 9 $neutral), (& $px 1.6))
                foreach ($f in 0.18, 0.31, 0.47) { $x0 = $W * $f; $g.DrawLine($hair, [single]$x0, [single]$H, [single]($x0 + $H * 0.95), [single]0) }
                $hair.Dispose()
                $d6 = (& $px 12)
                $br = New-Object System.Drawing.SolidBrush (& $C 230 $core)
                $g.FillEllipse($br, [single]($ox - $d6 / 2), [single]($oy - $d6 / 2), $d6, $d6); $br.Dispose()
            }
        }
        if (-not $NoSignature) {
            $font = New-Object System.Drawing.Font 'Bahnschrift Light', ([single][Math]::Max(6.0, $H * 0.016)), ([System.Drawing.FontStyle]::Regular), ([System.Drawing.GraphicsUnit]::Pixel)
            $g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
            $br = New-Object System.Drawing.SolidBrush (& $C 70 $neutral)
            $g.DrawString('SXTh3us', $font, $br, [single]($W * 0.035), [single]($H * 0.93))
            $br.Dispose(); $font.Dispose()
        }
        $g.Dispose()
        if ($Path) { $bmp.Save($Path, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose(); return }
        return $bmp
    }
}
. $SharedScript

# =============================== WORKER (roda em outro thread) ===============================
# Mode: run (aplica e mostra no console) | status | hw | apps | appx | analyze | health | dnstest | net | ram (so leitura)
$WorkerScript = {
    param($Mode, $Ids, $Sync, $Cfg, $Res)
    $ErrorActionPreference = 'Stop'
    $ProgressPreference = 'SilentlyContinue'
    $SXLang = $Cfg.Lang
    . ([scriptblock]::Create($Cfg.SharedText))
    if (-not ('SXNative' -as [type])) { Add-Type -TypeDefinition $Cfg.NativeSrc -ReferencedAssemblies System.Drawing }
    Add-Type -AssemblyName System.Drawing
    $Stats = @{ OK = 0; WARN = 0; ERRO = 0 }
    $Flags = @{ Explorer = $false; Reboot = $false; Nic = $false }
    $Run = @{ Base = ''; Journal = ($Mode -eq 'run'); Winget = $null }
    $Undo = New-Object System.Collections.Generic.List[object]
    $UndoSeen = @{}
    $Utf8 = New-Object System.Text.UTF8Encoding $false
    $RamGB = [int][Math]::Round((Get-CimInstance -ClassName Win32_ComputerSystem).TotalPhysicalMemory / 1GB)
    $MM = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management'
    $SP = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile'

    if ($Mode -eq 'run') {
        foreach ($d in @((Split-Path -Path $Cfg.LogFile -Parent), $Cfg.UndoDir)) { try { New-Item -ItemType Directory -Force -Path $d | Out-Null } catch { } }
    }

    function Log([string]$Msg, [string]$Lvl = 'INFO') {
        if ($Stats.ContainsKey($Lvl)) { $Stats[$Lvl]++ }
        if ($Mode -ne 'run' -and $Lvl -in 'INFO', 'OK') { return }
        $Sync.Queue.Enqueue("$Lvl|$Msg")
        if ($Mode -eq 'run') { try { [IO.File]::AppendAllText($Cfg.LogFile, ('{0} [{1}] {2}{3}' -f (Get-Date -Format 'HH:mm:ss'), $Lvl, $Msg, [Environment]::NewLine), $Utf8) } catch { } }
    }
    function Set-Status([string]$Text, [int]$Pct = -1) {
        $Res.Status = $Text
        if ($Pct -ge 0) { $Res.Progress = [Math]::Min(100, $Pct) }
    }

    # ------------------------------- desfazer -------------------------------
    # Cada ajuste guarda o estado anterior; "Desfazer ajustes" aplica os diarios do mais novo para o mais antigo.
    function Add-Undo([string]$Key, [hashtable]$Entry) {
        if (-not $Run.Journal) { return }
        $k = $Key.ToLowerInvariant()
        if ($UndoSeen.ContainsKey($k)) { return }
        $UndoSeen[$k] = 1
        $Undo.Add([pscustomobject]$Entry)
    }

    function Save-RegUndo([string]$Path, [string]$Name) {
        if (-not $Run.Journal -or $UndoSeen.ContainsKey("reg|$Path|$Name".ToLowerInvariant())) { return }
        $rn = if ($Name -eq '(default)') { '' } else { $Name }
        $e = @{ T = 'reg'; Path = $Path; Name = $Name; Exists = $false; Kind = ''; Data = $null }
        $key = Get-Item -LiteralPath $Path -ErrorAction SilentlyContinue
        if ($key -and ($key.GetValueNames() -contains $rn)) {
            $kind = $key.GetValueKind($rn)
            $val = $key.GetValue($rn, $null, 'DoNotExpandEnvironmentNames')
            $e.Exists = $true
            $e.Kind = [string]$kind
            if ($kind -eq 'Binary') { $e.Data = [Convert]::ToBase64String([byte[]]$val) }
            elseif ($kind -eq 'MultiString') { $e.Data = @($val) }
            else { $e.Data = $val }
        }
        Add-Undo "reg|$Path|$Name" $e
    }

    # guarda a chave mais alta que ainda nao existe: no desfazer ela e apagada se ficar vazia
    function Save-KeyUndo([string]$Path) {
        if (-not $Run.Journal -or (Test-Path -LiteralPath $Path)) { return }
        $top = $Path
        $parent = Split-Path -Path $top -Parent
        while ($parent -and -not (Test-Path -LiteralPath $parent)) { $top = $parent; $parent = Split-Path -Path $top -Parent }
        Add-Undo "key|$top" @{ T = 'key'; Path = $top }
    }

    function Save-SvcUndo([string]$Name) {
        $i = Get-ItemProperty -LiteralPath "HKLM:\SYSTEM\CurrentControlSet\Services\$Name" -ErrorAction SilentlyContinue
        if ($i) { Add-Undo "svc|$Name" @{ T = 'svc'; Name = $Name; Start = [int]$i.Start; Delayed = [int]$i.DelayedAutostart } }
    }

    function Save-Journal {
        if ($Undo.Count -eq 0 -or -not $Cfg.JournalFile) { return }
        try { [IO.File]::WriteAllText($Cfg.JournalFile, (ConvertTo-Json -InputObject @($Undo.ToArray()) -Depth 6), $Utf8) }
        catch { Log ((T 'Não foi possível salvar o diário do desfazer: {0}' 'Could not save the undo journal: {0}') -f $_.Exception.Message) 'WARN' }
    }

    function Invoke-WithSysMain([scriptblock]$Body) {
        # os cmdlets do MMAgent exigem o SysMain rodando
        $svc = Get-Service -Name SysMain -ErrorAction SilentlyContinue
        $restore = $null
        if ($svc -and $svc.Status -ne 'Running') {
            $restore = [string]$svc.StartType
            Set-Service -Name SysMain -StartupType Manual
            Start-Service -Name SysMain
        }
        try { & $Body }
        finally {
            if ($restore) {
                Stop-Service -Name SysMain -Force -ErrorAction SilentlyContinue
                Set-Service -Name SysMain -StartupType $restore
            }
        }
    }

    function Restore-Entry($E) {
        $ErrorActionPreference = 'Stop'
        switch ([string]$E.T) {
            'reg' {
                if ($E.Exists) {
                    $kind = [string]$E.Kind
                    if ($kind -notin 'String', 'ExpandString', 'DWord', 'QWord', 'Binary', 'MultiString') { return }
                    if (-not (Test-Path -LiteralPath $E.Path)) { New-Item -Path $E.Path -Force | Out-Null }
                    if ($kind -eq 'Binary') { $data = [byte[]][Convert]::FromBase64String([string]$E.Data) }
                    elseif ($kind -eq 'MultiString') { $data = [string[]]@($E.Data) }
                    elseif ($kind -eq 'DWord') { $data = [int32]$E.Data }
                    elseif ($kind -eq 'QWord') { $data = [int64]$E.Data }
                    else { $data = [string]$E.Data }
                    New-ItemProperty -LiteralPath $E.Path -Name $E.Name -Value $data -PropertyType $kind -Force | Out-Null
                } elseif (Test-Path -LiteralPath $E.Path) {
                    Remove-ItemProperty -LiteralPath $E.Path -Name $E.Name -ErrorAction SilentlyContinue
                }
            }
            'key' {
                if (Test-Path -LiteralPath $E.Path) {
                    $keys = @(Get-Item -LiteralPath $E.Path) + @(Get-ChildItem -LiteralPath $E.Path -Recurse -ErrorAction SilentlyContinue)
                    if (-not ($keys | Where-Object { $_.ValueCount -gt 0 })) { Remove-Item -LiteralPath $E.Path -Recurse -Force }
                }
            }
            'svc' {
                $mode = $null
                if ([int]$E.Start -eq 2) { $mode = $(if ([int]$E.Delayed -eq 1) { 'delayed-auto' } else { 'auto' }) }
                elseif ([int]$E.Start -eq 3) { $mode = 'demand' }
                elseif ([int]$E.Start -eq 4) { $mode = 'disabled' }
                if ($mode) { & sc.exe config $E.Name start= $mode | Out-Null }
            }
            'task' { Enable-ScheduledTask -TaskPath $E.Path -TaskName $E.Name | Out-Null }
            'bcd' {
                $old = [string]$E.Old
                if (-not $old) { & bcdedit.exe /deletevalue $E.Name | Out-Null }
                elseif ($old -match '^(yes|no|sim|n.o|true|false|on|off)$') { & bcdedit.exe /set $E.Name $(if ($old -match '^(y|s|t|on)') { 'yes' } else { 'no' }) | Out-Null }
                else { & bcdedit.exe /set $E.Name $old | Out-Null }
                $Flags.Reboot = $true
            }
            'pagefile' {
                $cs = Get-CimInstance -ClassName Win32_ComputerSystem
                if ($E.Auto) { Set-CimInstance -InputObject $cs -Property @{ AutomaticManagedPagefile = $true } }
                else {
                    if ($cs.AutomaticManagedPagefile) { Set-CimInstance -InputObject $cs -Property @{ AutomaticManagedPagefile = $false } }
                    foreach ($f in @($E.Files)) {
                        $pf = Get-CimInstance -ClassName Win32_PageFileSetting | Where-Object { $_.Name -eq $f.Name } | Select-Object -First 1
                        if ($pf) { Set-CimInstance -InputObject $pf -Property @{ InitialSize = [uint32]$f.Initial; MaximumSize = [uint32]$f.Max } }
                    }
                }
                $Flags.Reboot = $true
            }
            'mmagent' { Invoke-WithSysMain { Enable-MMAgent -MemoryCompression }; $Flags.Reboot = $true }
            'power' {
                if ($E.Scheme) {
                    if ($null -ne $E.Monitor) { & powercfg.exe /setacvalueindex $E.Scheme SUB_VIDEO VIDEOIDLE ([int64]$E.Monitor) | Out-Null }
                    if ($null -ne $E.Sleep) { & powercfg.exe /setacvalueindex $E.Scheme SUB_SLEEP STANDBYIDLE ([int64]$E.Sleep) | Out-Null }
                    & powercfg.exe /setactive $E.Scheme | Out-Null
                }
                if ($E.Hibernate) { & powercfg.exe /hibernate on | Out-Null }
            }
            'netsh' {
                & netsh.exe int tcp set heuristics default | Out-Null
                & netsh.exe int tcp set global autotuninglevel=normal | Out-Null
                & netsh.exe int tcp set global ecncapability=default | Out-Null
            }
            'nic' {
                Set-NetAdapterAdvancedProperty -Name $E.Adapter -RegistryKeyword $E.Keyword -RegistryValue ([string]$E.Value) -NoRestart
                $Flags.Nic = $true
            }
            'wmipower' {
                $pm = Get-CimInstance -Namespace root\wmi -ClassName MSPower_DeviceEnable -ErrorAction SilentlyContinue | Where-Object { $_.InstanceName -eq $E.Instance } | Select-Object -First 1
                if ($pm) { Set-CimInstance -InputObject $pm -Property @{ Enable = $true } }
            }
            'dns' {
                $n = Get-NetAdapter -Name $E.Alias -ErrorAction SilentlyContinue
                if (-not $n) { return }
                $static = @($E.Static | Where-Object { $_ })
                if ($static.Count) { Set-DnsClientServerAddress -InterfaceIndex $n.ifIndex -ServerAddresses $static }
                else { Set-DnsClientServerAddress -InterfaceIndex $n.ifIndex -ResetServerAddresses }
                Clear-DnsClientCache
            }
            'wallpaper' { if ($E.Path) { [void][SXNative]::SetWallpaper([string]$E.Path) } }
        }
    }

    # ------------------------------- utilitarios -------------------------------
    function Set-Reg {
        param([string]$Path, [string]$Name, $Value, [string]$Type = 'DWord')
        Save-KeyUndo $Path
        if (-not (Test-Path -LiteralPath $Path)) { New-Item -Path $Path -Force | Out-Null }
        Save-RegUndo $Path $Name
        New-ItemProperty -LiteralPath $Path -Name $Name -Value $Value -PropertyType $Type -Force | Out-Null
    }

    function Remove-RegValue([string]$Path, [string]$Name) {
        if ($null -eq (Get-RegValue $Path $Name)) { return }
        Save-RegUndo $Path $Name
        Remove-ItemProperty -LiteralPath $Path -Name $Name -ErrorAction SilentlyContinue
    }

    # roda um executavel de console e joga a saida no log em tempo real (com % de progresso)
    function Invoke-Logged {
        param([string]$Exe, [string]$Arguments, [string]$Label, [switch]$Unicode)
        $psi = New-Object System.Diagnostics.ProcessStartInfo $Exe, $Arguments
        $psi.UseShellExecute = $false
        $psi.RedirectStandardOutput = $true
        $psi.CreateNoWindow = $true
        if ($Unicode) { $psi.StandardOutputEncoding = [Text.Encoding]::Unicode }
        else { $psi.StandardOutputEncoding = [Text.Encoding]::GetEncoding([Globalization.CultureInfo]::CurrentCulture.TextInfo.OEMCodePage) }
        $p = [System.Diagnostics.Process]::Start($psi)
        $lastStep = -1
        $seen = @{}
        while ($null -ne ($line = $p.StandardOutput.ReadLine())) {
            $t = ($line -replace "`0", '').Trim()
            if (-not $t) { continue }
            $m = [regex]::Match($t, '(\d{1,3})(?:[.,]\d+)?\s*%')
            if ($m.Success) {
                $pct = [Math]::Min(100, [int]$m.Groups[1].Value)
                $Res.Status = '{0} - {1} {2}%' -f $Run.Base, $Label, $pct
                $step = [int][Math]::Floor($pct / 10)
                if ($step -gt $lastStep) { $lastStep = $step; Log ('{0}: {1}%' -f $Label, $pct) }
                continue
            }
            if ($t -match '^[=\[\]\s\-\.\|]+$') { continue }
            if ($seen.ContainsKey($t)) { continue }
            $seen[$t] = 1
            Log ('{0}: {1}' -f $Label, $t)
        }
        $p.WaitForExit()
        $Res.Status = $Run.Base
        return $p.ExitCode
    }

    function Set-NicKeywords([hashtable]$Map) {
        $eth = @(Get-EthAdapters)
        if ($eth.Count -eq 0) { Log (T 'Nenhuma placa Ethernet encontrada.' 'No Ethernet adapter found.') 'WARN'; return }
        foreach ($n in $eth) {
            $props = @(Get-NetAdapterAdvancedProperty -Name $n.Name -AllProperties -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName })
            $changed = 0
            foreach ($kw in $Map.Keys) {
                $p = $props | Where-Object { $_.RegistryKeyword -eq $kw } | Select-Object -First 1
                if (-not $p) { continue }
                $want = [string]$Map[$kw]
                if ($p.ValidRegistryValues -and ($p.ValidRegistryValues -notcontains $want)) { continue }
                $old = @($p.RegistryValue) -join ''
                if ($old -eq $want) { continue }
                Add-Undo "nic|$($n.Name)|$kw" @{ T = 'nic'; Adapter = $n.Name; Keyword = $kw; Value = $old }
                Set-NetAdapterAdvancedProperty -Name $n.Name -RegistryKeyword $kw -RegistryValue $want -NoRestart
                Log ((T '{0}: {1} desligado' '{0}: {1} disabled') -f $n.Name, $p.DisplayName) 'OK'
                $changed++
            }
            if ($changed -gt 0) { $Flags.Nic = $true }
            elseif ($props.Count -eq 0) { Log ((T '{0} não expõe opções avançadas' '{0} exposes no advanced options') -f $n.Name) 'WARN' }
        }
    }

    function Restart-Eth {
        $Flags.Nic = $false
        foreach ($n in (Get-EthAdapters)) {
            Log ((T 'Reiniciando a placa {0} (a internet cai por alguns segundos)...' 'Restarting adapter {0} (internet drops for a few seconds)...') -f $n.Name)
            Restart-NetAdapter -Name $n.Name -Confirm:$false
        }
        for ($t = 0; $t -lt 20; $t++) { Start-Sleep -Seconds 1; if (Get-EthAdapters -Up) { break } }
        Start-Sleep -Seconds 4
        if (Get-EthAdapters -Up) { Log (T 'Placa de rede de volta online' 'Network adapter back online') 'OK' } else { Log (T 'A placa ainda não reconectou: confira o cabo.' 'The adapter has not reconnected yet: check the cable.') 'WARN' }
    }

    function Measure-Target([string]$Path) {
        if (-not $Path -or -not (Test-Path -LiteralPath $Path)) { return @(0, 0) }
        $it = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
        if (-not $it) { return @(0, 0) }
        if (-not $it.PSIsContainer) { return @([double]$it.Length, 1) }
        $m = Get-ChildItem -LiteralPath $Path -Recurse -Force -File -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum
        return @([double]$m.Sum, [int]$m.Count)
    }

    function Clear-Folder([string]$Path) {
        if (-not $Path -or -not (Test-Path -LiteralPath $Path)) { return 0 }
        $before = (Measure-Target $Path)[0]
        Get-ChildItem -LiteralPath $Path -Force -ErrorAction SilentlyContinue | ForEach-Object {
            Remove-Item -LiteralPath $_.FullName -Recurse -Force -ErrorAction SilentlyContinue
        }
        return [Math]::Max(0.0, [double]($before - (Measure-Target $Path)[0]))
    }

    function Remove-Target([string]$Path) {
        if (-not $Path -or -not (Test-Path -LiteralPath $Path)) { return 0 }
        $it = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
        if (-not $it) { return 0 }
        if ($it.PSIsContainer) { return Clear-Folder $Path }
        $len = [double]$it.Length
        try { Remove-Item -LiteralPath $Path -Force -ErrorAction Stop; return $len } catch { return 0 }
    }

    function Restart-Shell {
        $Flags.Explorer = $false
        Log (T 'Reiniciando o Explorer...' 'Restarting Explorer...')
        Get-Process -Name explorer -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
        for ($i = 0; $i -lt 12 -and -not (Get-Process -Name explorer -ErrorAction SilentlyContinue); $i++) { Start-Sleep -Milliseconds 500 }
        if (-not (Get-Process -Name explorer -ErrorAction SilentlyContinue)) {
            # o Explorer nao voltou sozinho: abre sem elevacao pelo agendador
            $act = New-ScheduledTaskAction -Execute "$env:WINDIR\explorer.exe"
            $pr = New-ScheduledTaskPrincipal -UserId ([Security.Principal.WindowsIdentity]::GetCurrent().Name) -LogonType Interactive -RunLevel Limited
            Register-ScheduledTask -TaskName 'SXTh3usExplorer' -Action $act -Principal $pr -Force | Out-Null
            Start-ScheduledTask -TaskName 'SXTh3usExplorer'
            Start-Sleep -Seconds 2
            Unregister-ScheduledTask -TaskName 'SXTh3usExplorer' -Confirm:$false
        }
        Log (T 'Explorer reiniciado' 'Explorer restarted') 'OK'
    }

    function Disable-Svc([string]$Name) {
        $s = Get-Service -Name $Name -ErrorAction SilentlyContinue
        if (-not $s) { return }
        if ([string]$s.StartType -eq 'Disabled' -and [string]$s.Status -eq 'Stopped') { return }
        Save-SvcUndo $Name
        try {
            if ([string]$s.Status -ne 'Stopped') { Stop-Service -Name $Name -Force -ErrorAction Stop -WarningAction SilentlyContinue }
            Set-Service -Name $Name -StartupType Disabled -ErrorAction Stop
            Log ((T 'Serviço desativado: {0}' 'Service disabled: {0}') -f $Name) 'OK'
        } catch {
            try {
                Set-ItemProperty -LiteralPath "HKLM:\SYSTEM\CurrentControlSet\Services\$Name" -Name Start -Value 4 -ErrorAction Stop
                Log ((T 'Serviço desativado: {0} (vale depois de reiniciar)' 'Service disabled: {0} (takes effect after restart)') -f $Name) 'OK'
                $Flags.Reboot = $true
            } catch { Log ('{0}: {1}' -f $Name, $_.Exception.Message) 'WARN' }
        }
    }

    function Disable-TaskSpec([string]$Spec) {
        $tp, $tn = $Spec -split '\|', 2
        $found = if ($tp -eq '*') { @(Get-ScheduledTask -TaskName $tn -ErrorAction SilentlyContinue) } else { @(Get-ScheduledTask -TaskPath $tp -TaskName $tn -ErrorAction SilentlyContinue) }
        foreach ($task in $found) {
            if ([string]$task.State -eq 'Disabled') { continue }
            try {
                Disable-ScheduledTask -TaskPath $task.TaskPath -TaskName $task.TaskName -ErrorAction Stop | Out-Null
                Add-Undo "task|$($task.TaskPath)$($task.TaskName)" @{ T = 'task'; Path = $task.TaskPath; Name = $task.TaskName }
                Log ((T 'Tarefa desativada: {0}' 'Task disabled: {0}') -f $task.TaskName) 'OK'
            } catch { Log ((T 'Tarefa protegida pelo Windows (mantida): {0}' 'Task protected by Windows (kept): {0}') -f $task.TaskName) }
        }
    }

    $Catalog = @(Get-SXCatalog $RamGB)
    $ById = @{}
    foreach ($it in $Catalog) { $ById[$it.Id] = $it }

    function Invoke-Tweak($Item) {
        $Choice = Get-ItemChoice $Item $Cfg.Choices
        $st = Get-TweakState $Item $Choice
        if ($st -eq 'na') { Log (T 'Não se aplica a este PC: pulado' 'Not applicable to this PC: skipped'); return }
        if ($st -eq 'on') { Log (T 'Já estava ativo: nada a fazer' 'Already active: nothing to do') 'OK'; return }
        $before = $Stats.OK
        foreach ($rg in $Item.RegList) { Set-Reg $rg.Path $rg.Name $rg.Value $rg.Type }
        foreach ($s in $Item.Svc) { Disable-Svc $s }
        foreach ($t in $Item.Tasks) { Disable-TaskSpec $t }
        if ($Item.Apply) { & $Item.Apply }
        if ($Item.Explorer) { $Flags.Explorer = $true }
        if ($Item.Reboot) { $Flags.Reboot = $true }
        if ($Stats.OK -eq $before) {
            if ($Item.RegList.Count -gt 0) { Log ((T 'Aplicado ({0} valores no registro)' 'Applied ({0} registry values)') -f $Item.RegList.Count) 'OK' }
            else { Log (T 'Aplicado' 'Applied') 'OK' }
        }
    }

    # ------------------------------- winget -------------------------------
    function Get-Winget {
        if ($Run.Winget) { return $Run.Winget }
        $local = Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\winget.exe'
        $wg = Get-Command winget.exe -ErrorAction SilentlyContinue
        if (-not $wg -and -not (Test-Path -LiteralPath $local)) {
            # Windows recem-instalado: o winget existe mas ainda nao foi registrado para o usuario
            Log (T 'winget ainda não registrado: registrando o Instalador de Aplicativo...' 'winget not registered yet: registering App Installer...')
            try { Add-AppxPackage -RegisterByFamilyName -MainPackage Microsoft.DesktopAppInstaller_8wekyb3d8bbwe -ErrorAction Stop } catch { }
            Start-Sleep -Seconds 2
            $wg = Get-Command winget.exe -ErrorAction SilentlyContinue
        }
        $Run.Winget = if ($wg) { $wg.Source } elseif (Test-Path -LiteralPath $local) { $local } else { $null }
        return $Run.Winget
    }

    function Add-PortableShortcut($Pkg) {
        $roots = @((Join-Path $env:ProgramFiles 'WinGet\Packages'), (Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Packages'))
        $exe = $null
        foreach ($r in $roots) {
            if (-not (Test-Path -LiteralPath $r)) { continue }
            $exe = Get-ChildItem -Path (Join-Path $r "$($Pkg.Id)_*") -Recurse -Filter $Pkg.Portable -File -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($exe) { break }
        }
        if (-not $exe) { Log ((T '{0}: executável não encontrado para criar o atalho.' '{0}: executable not found to create the shortcut.') -f $Pkg.Name) 'WARN'; return }
        $menu = if ($exe.FullName.StartsWith($env:ProgramFiles, [StringComparison]::OrdinalIgnoreCase)) { 'CommonPrograms' } else { 'Programs' }
        $lnkPath = Join-Path ([Environment]::GetFolderPath($menu)) "$($Pkg.Name).lnk"
        $ws = New-Object -ComObject WScript.Shell
        $lnk = $ws.CreateShortcut($lnkPath)
        $lnk.TargetPath = $exe.FullName
        $lnk.WorkingDirectory = $exe.DirectoryName
        $lnk.Save()
        Log ((T 'Atalho criado no menu Iniciar: {0}' 'Start menu shortcut created: {0}') -f $Pkg.Name) 'OK'
    }

    function Install-WingetPkg($Pkg) {
        $ErrorActionPreference = 'Continue'
        $exe = Get-Winget
        if (-not $exe) { Log (T 'winget não encontrado: atualize o "Instalador de Aplicativo" na Microsoft Store e tente de novo.' 'winget not found: update "App Installer" from the Microsoft Store and try again.') 'ERRO'; return }
        Log ((T 'Instalando {0}...' 'Installing {0}...') -f $Pkg.Name)
        $args2 = @('install', '--id', $Pkg.Id, '--exact', '--source', $Pkg.Source, '--silent', '--accept-package-agreements', '--accept-source-agreements', '--disable-interactivity')
        if ($Pkg.Location) {
            New-Item -ItemType Directory -Force -Path $Pkg.Location | Out-Null
            $args2 += @('--location', $Pkg.Location)
        }
        # pacote portatil: como admin, o winget recusa o escopo do usuario (0x8A15007D)
        if ($Pkg.Portable) { $args2 += @('--scope', 'machine') }
        $out = @(& $exe @args2 2>&1 | ForEach-Object { "$_".Trim() } | Where-Object { $_ -match '[A-Za-z]{3}' })
        $code = [int]$LASTEXITCODE
        $hex = '{0:X8}' -f $code
        $txt = $out -join ' '
        $ok = $true
        if ($code -eq 0) { Log ((T '{0} instalado' '{0} installed') -f $Pkg.Name) 'OK' }
        elseif (($hex -in @('8A150061', '8A15002B')) -or ($txt -match 'already installed|existing package|j[aá] (est[aá] )?instalad|No available upgrade|Nenhuma atualiza|newer version|mais recente')) { Log ((T '{0} já estava instalado' '{0} was already installed') -f $Pkg.Name) 'OK' }
        elseif (($hex -eq '8A150109') -or ($txt -match 'restart|reboot|reinicializ|reinicie')) { Log ((T '{0} instalado (termina de configurar ao reiniciar)' '{0} installed (finishes setup after restart)') -f $Pkg.Name) 'OK'; $Flags.Reboot = $true }
        else { $ok = $false; Log ('{0}: winget 0x{1} - {2}' -f $Pkg.Name, $hex, (($out | Select-Object -Last 2) -join ' | ')) 'WARN' }
        if ($ok -and $Pkg.Portable) { Add-PortableShortcut $Pkg }
    }

    # linhas do "winget upgrade" (so leitura: lista o que tem versao nova). $null = nao deu para verificar
    function Get-WingetUpgrades {
        $ErrorActionPreference = 'Continue'
        $exe = Get-Winget
        if (-not $exe) { return $null }
        try { $out = @(& $exe upgrade --accept-source-agreements --disable-interactivity 2>&1 | ForEach-Object { "$_" }) } catch { return $null }
        if (-not ($out -match '\S')) { return $null }
        return , $out
    }
    # $true = tem versao nova no winget, $false = em dia
    function Test-AppUpgrade($App, [string[]]$Lines) {
        foreach ($p in @($App.Pkgs)) {
            $rx = '(?i)(^|\s)' + [regex]::Escape($p.Id) + '(\s|$)'
            if ($Lines -match $rx) { return $true }
        }
        # Id cortado na tabela (...): compara pelo nome do programa no inicio da linha
        foreach ($m in @($App.Match | Where-Object { $_ })) {
            $rx2 = '(?i)' + ($m -replace '\$$', '(\s|$)')
            foreach ($l in $Lines) { if (($l -replace '^[\s\-\\|/]+', '') -match $rx2 -and $l -match [char]0x2026) { return $true } }
        }
        return $false
    }

    # ------------------------------- DNS e rede -------------------------------
    $DnsList = @(
        @{ Name = 'Cloudflare'; V4 = @('1.1.1.1', '1.0.0.1'); V6 = @('2606:4700:4700::1111', '2606:4700:4700::1001') }
        @{ Name = 'Google'; V4 = @('8.8.8.8', '8.8.4.4'); V6 = @('2001:4860:4860::8888', '2001:4860:4860::8844') }
        @{ Name = 'Quad9'; V4 = @('9.9.9.9', '149.112.112.112'); V6 = @('2620:fe::fe', '2620:fe::9') }
        @{ Name = 'OpenDNS'; V4 = @('208.67.222.222', '208.67.220.220'); V6 = @('2620:119:35::35', '2620:119:53::53') }
    )
    function Get-ActiveNics { @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Up' }) }
    function Get-CurrentDns {
        $out = @()
        foreach ($n in (Get-ActiveNics)) { $out += @((Get-DnsClientServerAddress -InterfaceIndex $n.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue).ServerAddresses) }
        return @($out | Where-Object { $_ } | Select-Object -Unique)
    }
    function Test-LocalIp([string]$Ip) {
        return ($Ip -match '^(10\.|127\.|192\.168\.|169\.254\.|172\.(1[6-9]|2\d|3[01])\.|fe80:|fc|fd)')
    }
    function Test-DnsLatency([string]$Server) {
        $names = 'www.microsoft.com', 'www.google.com', 'store.steampowered.com', 'www.epicgames.com', 'discord.com', 'www.youtube.com', 'github.com', 'www.cloudflare.com'
        $times = New-Object System.Collections.Generic.List[double]
        $fail = 0
        foreach ($round in 1..2) {
            foreach ($nm in $names) {
                $sw = [Diagnostics.Stopwatch]::StartNew()
                try { Resolve-DnsName -Name $nm -Server $Server -Type A -DnsOnly -NoHostsFile -QuickTimeout -ErrorAction Stop | Out-Null; $sw.Stop(); $times.Add($sw.Elapsed.TotalMilliseconds) }
                catch { $fail++ }
            }
        }
        if ($times.Count -eq 0) { return @{ Ms = -1; Fail = $fail } }
        $sorted = @($times | Sort-Object)
        return @{ Ms = [Math]::Round($sorted[[int][Math]::Floor(($sorted.Count - 1) / 2)], 1); Fail = $fail }
    }
    function Test-DnsAll {
        $cur = @(Get-CurrentDns)
        $list = New-Object System.Collections.Generic.List[object]
        $i = 0
        $total = $DnsList.Count + [Math]::Min(1, $cur.Count)
        if ($cur.Count) {
            Set-Status ((T 'Testando o DNS atual ({0})...' 'Testing current DNS ({0})...') -f $cur[0]) 5
            $r = Test-DnsLatency $cur[0]
            $known = $DnsList | Where-Object { $_.V4 -contains $cur[0] } | Select-Object -First 1
            $list.Add([pscustomobject]@{ Name = $(if ($known) { $known.Name } else { T 'Atual' 'Current' }); Ip = $cur[0]; Ms = $r.Ms; Fail = $r.Fail; Current = $true; V4 = @($cur); V6 = @() })
            $i++
        }
        foreach ($d in $DnsList) {
            Set-Status ((T 'Testando {0}...' 'Testing {0}...') -f $d.Name) ([int](100 * $i / $total))
            $r = Test-DnsLatency $d.V4[0]
            $list.Add([pscustomobject]@{ Name = $d.Name; Ip = $d.V4[0]; Ms = $r.Ms; Fail = $r.Fail; Current = $false; V4 = $d.V4; V6 = $d.V6 })
            $i++
        }
        Set-Status (T 'Pronto' 'Done') 100
        return @($list | Sort-Object @{ Expression = { if ($_.Ms -lt 0) { 99999 } else { $_.Ms } } })
    }
    function Get-StaticDns($Nic) {
        $v4 = [string](Get-RegValue "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\$($Nic.InterfaceGuid)" 'NameServer')
        $v6 = [string](Get-RegValue "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip6\Parameters\Interfaces\$($Nic.InterfaceGuid)" 'NameServer')
        return @(($v4 -split '[,\s]+') + ($v6 -split '[,\s]+') | Where-Object { $_ })
    }
    function Invoke-DnsBest {
        $nics = @(Get-ActiveNics)
        if ($nics.Count -eq 0) { Log (T 'Nenhuma placa de rede conectada.' 'No connected network adapter.') 'WARN'; return }
        $cur = @(Get-CurrentDns)
        $gw = @(Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | ForEach-Object { $_.NextHop })
        $lan = @($cur | Where-Object { (Test-LocalIp $_) -and ($gw -notcontains $_) })
        if ($lan.Count) { Log ((T 'Seu DNS é um servidor da sua rede ({0}), como Pi-hole ou AdGuard Home: mantido.' 'Your DNS is a server on your network ({0}), like Pi-hole or AdGuard Home: kept.') -f ($lan -join ', ')) 'OK'; return }
        $res = @(Test-DnsAll)
        foreach ($r in $res) { Log ('{0} ({1}): {2}' -f $r.Name, $r.Ip, $(if ($r.Ms -lt 0) { T 'sem resposta' 'no answer' } else { "$($r.Ms) ms" })) }
        $best = $res | Where-Object { -not $_.Current -and $_.Ms -gt 0 -and $_.Fail -le 2 } | Select-Object -First 1
        $now = $res | Where-Object { $_.Current } | Select-Object -First 1
        if (-not $best) { Log (T 'Nenhum DNS público respondeu: nada mudou.' 'No public DNS answered: nothing changed.') 'WARN'; return }
        if ($now -and $best.V4 -contains $now.Ip) { Log ((T 'Você já usa o mais rápido ({0}).' 'You already use the fastest ({0}).') -f $best.Name) 'OK'; return }
        if ($now -and $now.Ms -gt 0 -and $best.Ms -gt $now.Ms * 0.85) { Log ((T 'O DNS atual ({0} ms) já é tão rápido quanto o melhor público ({1}, {2} ms): mantido.' 'Current DNS ({0} ms) is as fast as the best public one ({1}, {2} ms): kept.') -f $now.Ms, $best.Name, $best.Ms) 'OK'; return }
        foreach ($n in $nics) {
            Add-Undo "dns|$($n.Name)" @{ T = 'dns'; Alias = $n.Name; Static = @(Get-StaticDns $n) }
            $v6ok = [bool](Get-NetIPAddress -InterfaceIndex $n.ifIndex -AddressFamily IPv6 -ErrorAction SilentlyContinue | Where-Object { $_.PrefixOrigin -in 'RouterAdvertisement', 'Dhcp', 'Manual' -and $_.IPAddress -notmatch '^fe80' })
            $servers = @($best.V4) + $(if ($v6ok) { @($best.V6) } else { @() })
            Set-DnsClientServerAddress -InterfaceIndex $n.ifIndex -ServerAddresses $servers
            Log ((T '{0}: DNS {1} ({2})' '{0}: DNS {1} ({2})') -f $n.Name, $best.Name, ($servers -join ', ')) 'OK'
        }
        Clear-DnsClientCache
    }

    function Test-Connection2 {
        $info = [ordered]@{}
        $nic = Get-ActiveNics | Sort-Object { if ($_.PhysicalMediaType -eq '802.3') { 0 } else { 1 } } | Select-Object -First 1
        if (-not $nic) { $Res.Net = @{ Error = (T 'Nenhuma placa de rede conectada.' 'No connected network adapter.') }; return }
        $gw = Get-NetRoute -DestinationPrefix '0.0.0.0/0' -InterfaceIndex $nic.ifIndex -ErrorAction SilentlyContinue | Sort-Object RouteMetric | Select-Object -First 1
        $info.Adapter = '{0} ({1})' -f $nic.Name, $nic.LinkSpeed
        $ping = New-Object System.Net.NetworkInformation.Ping
        $targets = @()
        if ($gw -and $gw.NextHop -ne '0.0.0.0') { $targets += , @((T 'Roteador' 'Router'), $gw.NextHop) }
        $targets += , @('Cloudflare', '1.1.1.1')
        $targets += , @('Google', '8.8.8.8')
        $rows = @()
        $k = 0
        foreach ($t in $targets) {
            Set-Status ((T 'Ping: {0}...' 'Ping: {0}...') -f $t[0]) (5 + $k * 15)
            $ms = New-Object System.Collections.Generic.List[double]
            $lost = 0
            for ($i = 0; $i -lt 20; $i++) {
                try { $r = $ping.Send($t[1], 1000); if ($r.Status -eq 'Success') { $ms.Add([double]$r.RoundtripTime) } else { $lost++ } } catch { $lost++ }
                Start-Sleep -Milliseconds 50
            }
            $jit = 0
            if ($ms.Count -gt 1) { $sum = 0; for ($i = 1; $i -lt $ms.Count; $i++) { $sum += [Math]::Abs($ms[$i] - $ms[$i - 1]) }; $jit = [Math]::Round($sum / ($ms.Count - 1), 1) }
            $avg = if ($ms.Count) { [Math]::Round(($ms | Measure-Object -Average).Average, 1) } else { -1 }
            $rows += , @{ Name = $t[0]; Ip = $t[1]; Avg = $avg; Min = $(if ($ms.Count) { ($ms | Measure-Object -Minimum).Minimum } else { -1 }); Max = $(if ($ms.Count) { ($ms | Measure-Object -Maximum).Maximum } else { -1 }); Jitter = $jit; Loss = [int](100 * $lost / 20) }
            $k++
        }
        $info.Ping = $rows
        Set-Status (T 'Velocidade de download (até 12 s)...' 'Download speed (up to 12 s)...') 55
        try {
            [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
            $req = [Net.HttpWebRequest]::Create('https://speed.cloudflare.com/__down?bytes=50000000')
            $req.Timeout = 15000
            $req.UserAgent = 'SXTh3us-Tweaks'
            $resp = $req.GetResponse()
            $st = $resp.GetResponseStream()
            $buf = New-Object byte[] 262144
            $total = 0
            $sw = [Diagnostics.Stopwatch]::StartNew()
            while ($sw.Elapsed.TotalSeconds -lt 12) {
                $n = $st.Read($buf, 0, $buf.Length)
                if ($n -le 0) { break }
                $total += $n
                if (($total % 4MB) -lt $buf.Length) { Set-Status ((T 'Download: {0:N0} Mbps...' 'Download: {0:N0} Mbps...') -f ($total * 8 / 1e6 / [Math]::Max(0.1, $sw.Elapsed.TotalSeconds))) ([int](55 + 40 * [Math]::Min(1.0, $sw.Elapsed.TotalSeconds / 12))) }
            }
            $sw.Stop()
            $st.Close(); $resp.Close()
            $info.Mbps = [Math]::Round($total * 8 / 1e6 / [Math]::Max(0.1, $sw.Elapsed.TotalSeconds), 1)
        } catch { $info.Mbps = -1; $info.SpeedError = $_.Exception.Message }
        Set-Status (T 'Pronto' 'Done') 100
        $Res.Net = $info
    }

    # ------------------------------- memoria RAM -------------------------------
    function Get-MemSnapshot {
        $s = [SXMem]::Status()
        $q = [SXMem]::Query()
        $standby = 0
        $modified = 0
        if ($q) { for ($i = 5; $i -le 12; $i++) { $standby += $q[$i] }; $modified = $q[2] }
        $page = [Environment]::SystemPageSize
        return @{ Total = [double]$s[0]; Avail = [double]$s[1]; Standby = [double]$standby * $page; Modified = [double]$modified * $page }
    }
    function Invoke-RamClean {
        $a = Get-MemSnapshot
        $priv = [SXMem]::EnablePrivileges()
        if ($priv -ne 0) { Log ((T 'Sem permissão para limpar a memória (0x{0:X8}).' 'No permission to clear memory (0x{0:X8}).') -f $priv) 'WARN'; return }
        $r1 = [SXMem]::EmptyWorkingSets()
        $r2 = [SXMem]::FlushModifiedList()
        $r3 = [SXMem]::PurgeStandbyList()
        Start-Sleep -Milliseconds 700
        $b = Get-MemSnapshot
        if ($r1 -ne 0 -or $r3 -ne 0) { Log ('NtSetSystemInformation: 0x{0:X8} 0x{1:X8} 0x{2:X8}' -f $r1, $r2, $r3) 'WARN' }
        Log ((T 'RAM livre: {0} -> {1} (liberados {2}; em espera antes: {3})' 'Free RAM: {0} -> {1} (freed {2}; standby before: {3})') -f (Format-Size $a.Avail), (Format-Size $b.Avail), (Format-Size ([Math]::Max(0.0, [double]($b.Avail - $a.Avail)))), (Format-Size $a.Standby)) 'OK'
        $Res.Ram = $b
    }

    # ------------------------------- limpeza -------------------------------
    function Get-OldDrivers {
        $all = @(Get-WindowsDriver -Online -ErrorAction Stop)
        $old = New-Object System.Collections.Generic.List[object]
        foreach ($grp in ($all | Group-Object { '{0}|{1}|{2}' -f (Split-Path $_.OriginalFileName -Leaf), $_.ProviderName, $_.ClassName })) {
            if ($grp.Count -lt 2) { continue }
            $sorted = @($grp.Group | Sort-Object @{ Expression = { try { [version]$_.Version } catch { [version]'0.0' } } }, @{ Expression = { $_.Date } } -Descending)
            foreach ($o in ($sorted | Select-Object -Skip 1)) { $old.Add($o) }
        }
        return $old.ToArray()
    }

    function Get-CatTargets($Cat) {
        if ($Cat.Kind -eq 'browser') { return @(Get-BrowserTargets $Cat.Sub @($Cfg.Browsers)) }
        return @($Cat.Paths)
    }

    function Measure-Cat($Cat) {
        switch ([string]$Cat.Kind) {
            'recycle' {
                $sum = 0; $cnt = 0
                $sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
                foreach ($drv in @(Get-PSDrive -PSProvider FileSystem -ErrorAction SilentlyContinue)) {
                    $m = Measure-Target (Join-Path $drv.Root ('$Recycle.Bin\' + $sid))
                    $sum += $m[0]; $cnt += $m[1]
                }
                return @($sum, $cnt)
            }
            'components' { return @(-1, 0) }
            'drivers' {
                $sum = 0; $cnt = 0
                foreach ($d in (Get-OldDrivers)) { $m = Measure-Target (Split-Path $d.OriginalFileName -Parent); $sum += $m[0]; $cnt++ }
                return @($sum, $cnt)
            }
            default {
                $sum = 0; $cnt = 0
                foreach ($p in (Get-CatTargets $Cat)) { $m = Measure-Target $p; $sum += $m[0]; $cnt += $m[1] }
                return @($sum, $cnt)
            }
        }
    }

    function Invoke-Analyze {
        $cats = @(Get-SXCleanCats | Where-Object { @($Cfg.CleanIds) -contains $_.Id })
        $sizes = @{}; $files = @{}
        for ($i = 0; $i -lt $cats.Count; $i++) {
            $c = $cats[$i]
            Set-Status ((T 'Analisando: {0}' 'Analyzing: {0}') -f (Get-Tx $c.Title)) ([int](100 * $i / [Math]::Max(1, $cats.Count)))
            try { $m = Measure-Cat $c; $sizes[$c.Id] = $m[0]; $files[$c.Id] = $m[1] } catch { $sizes[$c.Id] = -1; $files[$c.Id] = 0 }
            $Res.Sizes = $sizes.Clone(); $Res.Files = $files.Clone()
        }
        Set-Status (T 'Análise concluída' 'Analysis complete') 100
    }

    function Invoke-Clean {
        $cats = @(Get-SXCleanCats | Where-Object { @($Cfg.CleanIds) -contains $_.Id })
        $freed = @{}
        $total = 0
        foreach ($c in $cats) {
            $name = Get-Tx $c.Title
            $Res.Status = '{0} - {1}' -f $Run.Base, $name
            $f = 0
            try {
                switch ([string]$c.Kind) {
                    'recycle' {
                        $f = (Measure-Cat $c)[0]
                        if ($f -gt 0) { Clear-RecycleBin -Force -ErrorAction Stop } else { $f = 0 }
                    }
                    'wu' {
                        $wu = Get-Service -Name wuauserv -ErrorAction SilentlyContinue
                        if ($wu) {
                            try { Stop-Service -Name wuauserv -Force -ErrorAction Stop } catch { }
                            for ($i = 0; $i -lt 20 -and (Get-Service -Name wuauserv).Status -ne 'Stopped'; $i++) { Start-Sleep -Milliseconds 500 }
                            foreach ($p in (Get-CatTargets $c)) { $f += Clear-Folder $p }
                            if ((Get-Service -Name wuauserv).StartType -ne 'Disabled') { try { Start-Service -Name wuauserv -ErrorAction Stop } catch { } }
                        }
                    }
                    'do' {
                        $before = (Measure-Cat $c)[0]
                        try { Delete-DeliveryOptimizationCache -Force -ErrorAction Stop } catch { foreach ($p in (Get-CatTargets $c)) { [void](Clear-Folder $p) } }
                        $f = [Math]::Max(0.0, [double]($before - (Measure-Cat $c)[0]))
                    }
                    'components' {
                        Log (T 'DISM: removendo componentes antigos (alguns minutos)...' 'DISM: removing old components (a few minutes)...')
                        $free0 = (Get-PSDrive -Name $env:SystemDrive.TrimEnd(':')).Free
                        $code = Invoke-Logged 'dism.exe' '/Online /Cleanup-Image /StartComponentCleanup' 'DISM'
                        if ($code -ne 0) { Log ('DISM: {0} (0x{0:X8})' -f $code) 'WARN' }
                        $f = [Math]::Max(0.0, [double]((Get-PSDrive -Name $env:SystemDrive.TrimEnd(':')).Free - $free0))
                    }
                    'drivers' {
                        $ErrorActionPreference = 'Continue'
                        $n = 0; $kept = 0
                        foreach ($d in (Get-OldDrivers)) {
                            $sz = (Measure-Target (Split-Path $d.OriginalFileName -Parent))[0]
                            $out = (& pnputil.exe /delete-driver $d.Driver 2>&1 | Out-String).Trim()
                            if ($LASTEXITCODE -eq 0) { $f += $sz; $n++; Log ('{0} {1} ({2} {3})' -f (T 'Removido:' 'Removed:'), $d.Driver, $d.ProviderName, $d.Version) 'OK' }
                            else { $kept++ }
                        }
                        Log ((T 'Drivers antigos removidos: {0} | mantidos (em uso): {1}' 'Old drivers removed: {0} | kept (in use): {1}') -f $n, $kept)
                    }
                    'winold' {
                        $ErrorActionPreference = 'Continue'
                        foreach ($p in (Get-CatTargets $c)) {
                            if (-not (Test-Path -LiteralPath $p)) { continue }
                            $sz = (Measure-Target $p)[0]
                            Log ((T 'Apagando {0}...' 'Deleting {0}...') -f $p)
                            & takeown.exe /F $p /R /A /D Y 2>&1 | Out-Null
                            & icacls.exe $p /grant '*S-1-5-32-544:F' /T /C /Q 2>&1 | Out-Null
                            Remove-Item -LiteralPath $p -Recurse -Force -ErrorAction SilentlyContinue
                            $f += [Math]::Max(0.0, [double]($sz - (Measure-Target $p)[0]))
                        }
                    }
                    'browser' {
                        foreach ($b in (Get-SXBrowsers | Where-Object { @($Cfg.Browsers) -contains $_.Id })) {
                            if ($c.Sub -eq 'history' -and $b.Kind -eq 'firefox') { continue }
                            $procs = @(Get-Process -Name $b.Proc -ErrorAction SilentlyContinue)
                            if ($procs | Where-Object { $_.MainWindowHandle -ne [IntPtr]::Zero }) { Log ((T '{0} está aberto: feche e limpe de novo.' '{0} is open: close it and clean again.') -f $b.Name) 'WARN'; continue }
                            if ($procs) { $procs | Stop-Process -Force -ErrorAction SilentlyContinue; Start-Sleep -Milliseconds 900 }
                            foreach ($p in (Get-BrowserTargets $c.Sub @($b.Id))) { $f += Remove-Target $p }
                        }
                    }
                    default { foreach ($p in (Get-CatTargets $c)) { $f += Remove-Target $p } }
                }
                if ($c.Id -eq 'Temp') { $ErrorActionPreference = 'Continue'; & ipconfig.exe /flushdns 2>&1 | Out-Null; $ErrorActionPreference = 'Stop' }
                Log ('{0}: {1}' -f $name, (Format-Size $f)) 'OK'
            } catch { Log ('{0}: {1}' -f $name, $_.Exception.Message) 'WARN' }
            $freed[$c.Id] = $f
            $total += $f
        }
        $Res.Freed = $freed
        Log ((T 'Limpeza: {0} liberados' 'Cleanup: {0} freed') -f (Format-Size $total)) 'OK'
    }

    # ------------------------------- apps da Store -------------------------------
    function Set-GameBarProtocols {
        # sem a Game Bar, jogos e o atalho Win+G abrem um aviso "precisa de um app": aponta os links para um programa inofensivo
        foreach ($p in 'ms-gamingoverlay', 'ms-gamebar', 'ms-gamebarservices') {
            $k = "HKCU:\Software\Classes\$p"
            Set-Reg $k '(default)' "URL:$p" 'String'
            Set-Reg $k 'URL Protocol' '' 'String'
            Set-Reg $k 'NoOpenWith' '' 'String'
            Set-Reg "$k\shell\open\command" '(default)' "`"$env:SystemRoot\System32\systray.exe`"" 'String'
        }
        Log (T 'Atalhos da Game Bar redirecionados (sem aviso de "precisa de um app")' 'Game Bar links redirected (no "you need an app" prompt)') 'OK'
    }

    function Invoke-RemoveAppx {
        $ErrorActionPreference = 'Continue'
        $prov = @(Get-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue)
        $n = 0
        $xbox = $false
        foreach ($pat in @($Cfg.RemoveNames)) {
            $pk = @(Get-AppxPackage -AllUsers -Name $pat -ErrorAction SilentlyContinue | Where-Object { -not $_.NonRemovable })
            if ($pk.Count -eq 0) { $pk = @(Get-AppxPackage -Name $pat -ErrorAction SilentlyContinue | Where-Object { -not $_.NonRemovable }) }
            foreach ($p in $pk) {
                try { Remove-AppxPackage -Package $p.PackageFullName -AllUsers -ErrorAction Stop; $n++; Log ((T 'Removido: {0}' 'Removed: {0}') -f $p.Name) 'OK' }
                catch {
                    try { Remove-AppxPackage -Package $p.PackageFullName -ErrorAction Stop; $n++; Log ((T 'Removido: {0}' 'Removed: {0}') -f $p.Name) 'OK' }
                    catch { Log ('{0}: {1}' -f $p.Name, $_.Exception.Message) 'WARN' }
                }
                if ($p.Name -match 'XboxGamingOverlay') { $xbox = $true }
            }
            foreach ($pp in ($prov | Where-Object { $_.DisplayName -like $pat })) {
                try { Remove-AppxProvisionedPackage -Online -PackageName $pp.PackageName -ErrorAction Stop | Out-Null } catch { }
            }
        }
        if ($xbox) { Set-GameBarProtocols }
        if ($n -eq 0) { Log (T 'Nenhum dos apps escolhidos estava instalado.' 'None of the chosen apps was installed.') 'OK' }
        Log (T 'Apps removidos não voltam pelo Desfazer: reinstale pela Microsoft Store se precisar.' 'Removed apps do not come back with Undo: reinstall from the Microsoft Store if needed.')
    }

    function Invoke-RemoveOneDrive {
        $ErrorActionPreference = 'Continue'
        $od = $env:OneDrive
        if ($od -and (Test-Path -LiteralPath $od)) {
            $cnt = @(Get-ChildItem -LiteralPath $od -Recurse -File -Force -ErrorAction SilentlyContinue | Select-Object -First 1).Count
            if ($cnt) { Log ((T 'Seus arquivos em {0} ficam no PC. Arquivos só na nuvem continuam na nuvem.' 'Your files in {0} stay on the PC. Cloud-only files stay in the cloud.') -f $od) 'NOTE' }
        }
        Get-Process -Name OneDrive -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
        $setups = @("$env:SystemRoot\System32\OneDriveSetup.exe", "$env:SystemRoot\SysWOW64\OneDriveSetup.exe") + @(Get-ChildItem -Path "$env:LOCALAPPDATA\Microsoft\OneDrive\*\OneDriveSetup.exe" -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName })
        $done = $false
        foreach ($s in $setups) {
            if (-not (Test-Path -LiteralPath $s)) { continue }
            Start-Process -FilePath $s -ArgumentList '/uninstall' -Wait -WindowStyle Hidden
            $done = $true
        }
        $wg = Get-Winget
        if ($wg) { & $wg uninstall --id Microsoft.OneDrive --exact --silent --accept-source-agreements --disable-interactivity 2>&1 | Out-Null; if ($LASTEXITCODE -eq 0) { $done = $true } }
        Set-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\OneDrive' 'DisableFileSyncNGSC' 1
        Set-Reg 'HKCU:\Software\Classes\CLSID\{018D5C66-4533-4307-9B53-224DE2ED1FE6}' 'System.IsPinnedToNameSpaceTree' 0
        Remove-RegValue 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' 'OneDrive'
        $Flags.Explorer = $true
        if ($done) { Log (T 'OneDrive removido e bloqueado de voltar sozinho' 'OneDrive removed and blocked from coming back') 'OK' } else { Log (T 'OneDrive não estava instalado: só o bloqueio foi aplicado.' 'OneDrive was not installed: only the block was applied.') 'OK' }
    }

    # ------------------------------- tema -------------------------------
    function Set-WindowsAccent([int]$Hue, [bool]$Bar = $true, [bool]$Title = $true) {
        $h = if ($Hue -lt 0) { 215.0 } else { [double]$Hue }
        $s = if ($Hue -lt 0) { 0.10 } else { 0.55 }
        $vals = 0.97, 0.91, 0.85, 0.78, 0.62, 0.47, 0.33
        $sats = ($s * 0.32), ($s * 0.55), ($s * 0.8), $s, $s, $s, $s
        $pal = New-Object System.Collections.Generic.List[byte]
        $rgb = @()
        for ($i = 0; $i -lt 7; $i++) {
            $c = [SXColor]::HsvToRgb($h, $sats[$i], $vals[$i])
            $rgb += , $c
            $pal.AddRange([byte[]]@($c[0], $c[1], $c[2], 0))
        }
        $pal.AddRange([byte[]]@(0x5A, 0x5E, 0x66, 0))
        $base = $rgb[3]
        $dark = $rgb[5]
        $abgr = { param($c) [BitConverter]::ToInt32([byte[]]@($c[0], $c[1], $c[2], 0xFF), 0) }
        $argb = [BitConverter]::ToInt32([byte[]]@($base[2], $base[1], $base[0], 0xC4), 0)
        $acc = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Accent'
        $dwm = 'HKCU:\Software\Microsoft\Windows\DWM'
        Set-Reg $acc 'AccentPalette' $pal.ToArray() 'Binary'
        Set-Reg $acc 'AccentColorMenu' (& $abgr $base)
        Set-Reg $acc 'StartColorMenu' (& $abgr $dark)
        Set-Reg $dwm 'AccentColor' (& $abgr $base)
        Set-Reg $dwm 'ColorizationColor' $argb
        Set-Reg $dwm 'ColorizationAfterglow' $argb
        Set-Reg $dwm 'ColorPrevalence' ([int]$Title)
        Set-Reg $dwm 'EnableWindowColorization' ([int]$Title)
        Set-Reg $SXPersonalize 'ColorPrevalence' ([int]$Bar)
        Set-Reg 'HKCU:\Control Panel\Desktop' 'AutoColorization' 0
        [SXNative]::Broadcast('ImmersiveColorSet')
        $Flags.Explorer = $true
        if ($Bar -and (Get-RegValue $SXPersonalize 'SystemUsesLightTheme') -eq 1) { Log (T 'A cor na barra e no Iniciar só aparece com o tema do Windows escuro (Tema > Tema do Windows).' 'The color on the taskbar and Start only shows with the dark Windows theme (Theme > Windows theme).') 'WARN' }
        $where = @()
        if ($Bar) { $where += T 'barra de tarefas e Iniciar' 'taskbar and Start' }
        if ($Title) { $where += T 'barras de título e bordas' 'title bars and borders' }
        if (-not $where) { $where += T 'destaques do Windows' 'Windows highlights' }
        Log ((T 'Cor #{0:X2}{1:X2}{2:X2} aplicada: {3}' 'Color #{0:X2}{1:X2}{2:X2} applied: {3}') -f $base[0], $base[1], $base[2], ($where -join ', ')) 'OK'
    }

    # cor padrao do Windows 11 (azul #0078D4), sem cor na barra, Iniciar e bordas
    function Reset-WindowsAccent {
        $acc = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Accent'
        $dwm = 'HKCU:\Software\Microsoft\Windows\DWM'
        $pal = [byte[]](0x99, 0xEB, 0xFF, 0, 0x4C, 0xC2, 0xFF, 0, 0x00, 0x91, 0xF8, 0, 0x00, 0x78, 0xD4, 0, 0x00, 0x67, 0xC0, 0, 0x00, 0x3E, 0x92, 0, 0x00, 0x1A, 0x68, 0, 0xF7, 0x63, 0x0C, 0)
        $blue = [BitConverter]::ToInt32([byte[]](0x00, 0x78, 0xD4, 0xFF), 0)
        $argb = [BitConverter]::ToInt32([byte[]](0xD4, 0x78, 0x00, 0xC4), 0)
        Set-Reg $acc 'AccentPalette' $pal 'Binary'
        Set-Reg $acc 'AccentColorMenu' $blue
        Set-Reg $acc 'StartColorMenu' ([BitConverter]::ToInt32([byte[]](0x00, 0x67, 0xC0, 0xFF), 0))
        Set-Reg $dwm 'AccentColor' $blue
        Set-Reg $dwm 'ColorizationColor' $argb
        Set-Reg $dwm 'ColorizationAfterglow' $argb
        Set-Reg $dwm 'ColorPrevalence' 0
        Set-Reg $dwm 'EnableWindowColorization' 0
        Set-Reg $SXPersonalize 'ColorPrevalence' 0
        Set-Reg 'HKCU:\Control Panel\Desktop' 'AutoColorization' 0
        [SXNative]::Broadcast('ImmersiveColorSet')
        $Flags.Explorer = $true
        Log (T 'Cor padrão do Windows restaurada (azul, sem cor na barra, Iniciar e bordas)' 'Windows default color restored (blue, no color on the taskbar, Start and borders)') 'OK'
    }

    function Invoke-Wallpaper {
        $W = 3840; $H = 2160
        $d = @([SXNative]::Displays()) | Select-Object -First 1
        if ($d) { $p = $d -split '\|'; if ([int]$p[0] -ge 640 -and [int]$p[1] -ge 480) { $W = [int]$p[0]; $H = [int]$p[1] } }
        New-Item -ItemType Directory -Path $Cfg.WallpaperDir -Force | Out-Null
        $hueTag = if ([int]$Cfg.Hue -lt 0) { 'grafite' } else { [string]$Cfg.Hue }
        $file = Join-Path $Cfg.WallpaperDir ('sxth3us-{0}-{1}-{2}x{3}.png' -f $Cfg.WallStyle.ToLowerInvariant(), $hueTag, $W, $H)
        Log ((T 'Gerando wallpaper {0}x{1} no próprio PC...' 'Generating {0}x{1} wallpaper on this PC...') -f $W, $H)
        New-SXWallpaper -Path $file -W $W -H $H -Hue ([int]$Cfg.Hue) -Style $Cfg.WallStyle
        $dk = 'HKCU:\Control Panel\Desktop'
        Add-Undo 'wallpaper' @{ T = 'wallpaper'; Path = [string](Get-RegValue $dk 'WallPaper') }
        Set-Reg $dk 'WallpaperStyle' '10' 'String'
        Set-Reg $dk 'TileWallpaper' '0' 'String'
        if ([SXNative]::SetWallpaper($file)) { Log ((T 'Wallpaper aplicado: {0}' 'Wallpaper applied: {0}') -f $file) 'OK' } else { Log (T 'O Windows recusou o wallpaper.' 'Windows rejected the wallpaper.') 'ERRO' }
        if ($Cfg.AccentBar -or $Cfg.AccentTitle) { Set-WindowsAccent ([int]$Cfg.Hue) ([bool]$Cfg.AccentBar) ([bool]$Cfg.AccentTitle) }
    }

    # ------------------------------- saude -------------------------------
    $Health = New-Object System.Collections.Generic.List[object]
    function Add-Check([string]$Sev, [string]$Title, [string]$Detail = '', [string]$Fix = '') {
        $Health.Add([pscustomobject]@{ Sev = $Sev; Title = $Title; Detail = $Detail; Fix = $Fix })
    }

    $SvcDefaults = [ordered]@{
        CryptSvc = 2; Dnscache = 2; Winmgmt = 2; EventLog = 2; mpssvc = 2; BFE = 2; Audiosrv = 2; AudioEndpointBuilder = 2; Dhcp = 2; nsi = 2
        Schedule = 2; Themes = 2; FontCache = 2; ShellHWDetection = 2; WlanSvc = 2
        wuauserv = 3; BITS = 3; UsoSvc = 3; DoSvc = 3; InstallService = 3; AppXSvc = 3; ClipSVC = 3; StorSvc = 3; TokenBroker = 3; wlidsvc = 3
        LicenseManager = 3; XblAuthManager = 3; XboxGipSvc = 3; XboxNetApiSvc = 3; W32Time = 3; netprofm = 3; NlaSvc = 3; TrustedInstaller = 3; msiserver = 3; camsvc = 3
    }

    function Invoke-HealthScan {
        $ErrorActionPreference = 'Continue'
        $dp = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows Defender'
        $sysPol = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System'
        $wuPol = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'
        $gd = 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers'

        Set-Status (T 'Segurança...' 'Security...') 5
        try {
            $off = @(Get-NetFirewallProfile -ErrorAction Stop | Where-Object { "$($_.Enabled)" -eq 'False' } | ForEach-Object { $_.Name })
            if ($off.Count) { Add-Check 'bad' (T 'Firewall desligado' 'Firewall off') ((T 'Perfis sem proteção: {0}.' 'Unprotected profiles: {0}.') -f ($off -join ', ')) 'Fix:Firewall' }
            else { Add-Check 'ok' (T 'Firewall ligado' 'Firewall on') }
        } catch { }
        try {
            $avs = @(Get-CimInstance -Namespace root/SecurityCenter2 -ClassName AntiVirusProduct -ErrorAction Stop)
            $on = @($avs | Where-Object { $b = ([int]$_.productState -shr 8) -band 0xFF; $b -eq 0x10 -or $b -eq 0x11 })
            if ($on.Count -eq 0) { Add-Check 'bad' (T 'Nenhum antivírus ativo' 'No active antivirus') (T 'Ligue a Proteção em tempo real em Segurança do Windows > Proteção contra vírus e ameaças.' 'Turn on Real-time protection in Windows Security > Virus & threat protection.') 'Open:windowsdefender:' }
            else { Add-Check 'ok' ((T 'Antivírus ativo: {0}' 'Active antivirus: {0}') -f (($on | ForEach-Object { $_.displayName }) -join ', ')) }
        } catch { }
        if ((Get-RegValue $dp 'DisableAntiSpyware') -eq 1 -or (Get-RegValue "$dp\Real-Time Protection" 'DisableRealtimeMonitoring') -eq 1) {
            Add-Check 'bad' (T 'Defender desligado por política' 'Defender disabled by policy') (T 'Algum programa de "otimização" desligou o Defender pelo registro.' 'Some "optimizer" disabled Defender through the registry.') 'Fix:DefenderPolicy'
        }
        if ((Get-RegValue $sysPol 'EnableLUA') -eq 0) { Add-Check 'bad' (T 'Controle de Conta de Usuário (UAC) desligado' 'User Account Control (UAC) off') (T 'Qualquer programa roda como administrador sem avisar, e apps da Store podem quebrar.' 'Any program runs as administrator without asking, and Store apps may break.') 'Fix:Uac' }
        elseif ((Get-RegValue $sysPol 'ConsentPromptBehaviorAdmin') -eq 0) { Add-Check 'warn' (T 'UAC sem confirmação' 'UAC without prompts') (T 'Programas viram administrador sem perguntar.' 'Programs become administrator without asking.') 'Fix:Uac' }
        else { Add-Check 'ok' (T 'UAC ligado' 'UAC on') }
        try { $sb = Confirm-SecureBootUEFI -ErrorAction Stop } catch { $sb = $null }
        if ($sb -eq $false) { Add-Check 'info' (T 'Secure Boot desligado' 'Secure Boot off') (T 'Alguns anti-cheats (Vanguard, FACEIT, Battlefield 6) exigem Secure Boot. Ele é ligado na BIOS.' 'Some anti-cheats (Vanguard, FACEIT, Battlefield 6) require Secure Boot. It is enabled in the BIOS.') }
        try { $tpm = Get-Tpm -ErrorAction Stop; if (-not $tpm.TpmPresent -or -not $tpm.TpmReady) { Add-Check 'info' (T 'TPM não está pronto' 'TPM not ready') (T 'Ative o fTPM (AMD) ou PTT (Intel) na BIOS.' 'Enable fTPM (AMD) or PTT (Intel) in the BIOS.') } } catch { }

        Set-Status (T 'Serviços...' 'Services...') 18
        $bad = @()
        foreach ($k in $SvcDefaults.Keys) {
            $st = Get-RegValue "HKLM:\SYSTEM\CurrentControlSet\Services\$k" 'Start'
            if ($st -eq 4) { $bad += $k }
        }
        if ($bad.Count) { Add-Check 'bad' (T 'Serviços importantes desativados' 'Important services disabled') (($bad -join ', ') + ' - ' + (T 'pode quebrar Windows Update, Store, Xbox, som ou rede.' 'may break Windows Update, Store, Xbox, sound or network.')) 'Fix:Services' }
        else { Add-Check 'ok' (T 'Serviços essenciais em ordem' 'Essential services OK') }
        if ([string](Get-Service -Name DiagTrack -ErrorAction SilentlyContinue).Status -eq 'Running') { Add-Check 'info' (T 'Serviço de telemetria rodando (DiagTrack)' 'Telemetry service running (DiagTrack)') '' 'SvcTelemetry' }

        Set-Status (T 'Rede e firewall...' 'Network and firewall...') 30
        $hostsFile = "$env:WINDIR\System32\drivers\etc\hosts"
        $lines = @(Get-Content -LiteralPath $hostsFile -ErrorAction SilentlyContinue)
        $active = @($lines | Where-Object { $_ -match '^\s*[^#\s]' })
        $msLines = @($active | Where-Object { $_ -match '(microsoft|windows|msftncsi|msedge|live\.com|xbox|office|bing|skype|msn\.com|s-microsoft|windowsupdate|login\.live)' })
        if ($msLines.Count) { Add-Check 'warn' (T 'Arquivo hosts bloqueando a Microsoft' 'Hosts file blocking Microsoft') ((T '{0} linhas bloqueiam serviços da Microsoft: pode quebrar Windows Update, Store, Xbox e login.' '{0} lines block Microsoft services: may break Windows Update, Store, Xbox and sign-in.') -f $msLines.Count) 'Fix:Hosts' }
        elseif ($active.Count -gt 20) { Add-Check 'info' ((T 'Arquivo hosts com {0} entradas' 'Hosts file with {0} entries') -f $active.Count) (T 'Normal se você usa um bloqueador de anúncios pelo hosts.' 'Normal if you use a hosts-based ad blocker.') }
        try {
            $rules = @(Get-NetFirewallRule -Direction Outbound -Action Block -Enabled True -ErrorAction Stop | Where-Object { -not $_.Group })
            if ($rules.Count) { Add-Check 'info' ((T '{0} regras de firewall bloqueando saída' '{0} firewall rules blocking outbound traffic') -f $rules.Count) ((T 'Criadas por outros programas: {0}. Se algo parar de conectar, confira em Firewall > Regras de Saída.' 'Created by other programs: {0}. If something stops connecting, check Firewall > Outbound Rules.') -f ((@($rules | Select-Object -First 4 | ForEach-Object { $_.DisplayName })) -join ', ')) }
        } catch { }
        $wuOk = $true
        if ((Get-RegValue $wuPol 'DisableWindowsUpdateAccess') -eq 1 -or (Get-RegValue $wuPol 'DoNotConnectToWindowsUpdateInternetLocations') -eq 1 -or ((Get-RegValue "$wuPol\AU" 'UseWUServer') -eq 1)) {
            $wuOk = $false
            Add-Check 'bad' (T 'Windows Update bloqueado por política' 'Windows Update blocked by policy') (T 'Sem atualizações de segurança. Se este PC não é de empresa (WSUS), corrija.' 'No security updates. If this PC is not managed by a company (WSUS), fix it.') 'Fix:WuPolicy'
        }
        if ($wuOk -and (Get-RegValue "$wuPol\AU" 'NoAutoUpdate') -eq 1) { Add-Check 'warn' (T 'Atualizações automáticas desligadas' 'Automatic updates off') (T 'Prefira "Windows Update manual" (aba Interface): ele avisa e você instala quando quiser.' 'Prefer "Manual Windows Update" (Interface tab): it notifies and you install when you want.') 'Fix:WuPolicy' }
        if ((Get-RegValue 'HKLM:\SOFTWARE\Policies\Microsoft\WindowsStore' 'RemoveWindowsStore') -eq 1 -or (Get-RegValue 'HKLM:\SOFTWARE\Policies\Microsoft\WindowsStore' 'DisableStoreApps') -eq 1) {
            Add-Check 'warn' (T 'Microsoft Store bloqueada por política' 'Microsoft Store blocked by policy') (T 'Quebra a Store, o Xbox e o winget com fonte msstore.' 'Breaks the Store, Xbox and winget msstore source.') 'Fix:StorePolicy'
        }

        Set-Status (T 'Ajustes de desempenho...' 'Performance settings...') 45
        $cs = Get-CimInstance -ClassName Win32_ComputerSystem
        $pfs = @(Get-CimInstance -ClassName Win32_PageFileSetting -ErrorAction SilentlyContinue)
        if (-not $cs.AutomaticManagedPagefile -and $pfs.Count -eq 0) { Add-Check 'bad' (T 'Pagefile desligado' 'Pagefile disabled') (T 'Jogos pesados e shaders podem fechar sem aviso por falta de memória.' 'Heavy games and shaders may crash with out-of-memory errors.') 'Pagefile' }
        elseif (-not $cs.AutomaticManagedPagefile -and (($pfs | Measure-Object -Property InitialSize -Sum).Sum) -lt 4096) { Add-Check 'warn' (T 'Pagefile muito pequeno' 'Pagefile too small') (T 'Menos de 4 GB: ports pesados podem fechar.' 'Under 4 GB: heavy ports may crash.') 'Pagefile' }
        else { Add-Check 'ok' (T 'Pagefile ativo' 'Pagefile active') }
        $bcd = (& bcdedit.exe /enum '{current}' 2>&1 | Out-String)
        if ($LASTEXITCODE -eq 0) {
            if ($bcd -match '(?im)^\s*useplatformclock\s+(yes|sim)') { Add-Check 'warn' (T 'HPET forçado (useplatformclock)' 'Forced HPET (useplatformclock)') (T 'Deixa o relógio do sistema mais lento e costuma tirar FPS.' 'Makes the system timer slower and usually costs FPS.') 'Fix:BcdClock' }
            if ($bcd -match '(?im)^\s*tscsyncpolicy\s') { Add-Check 'warn' (T 'tscsyncpolicy alterado no boot' 'tscsyncpolicy changed in boot config') (T 'Ajuste de "otimizador" sem ganho comprovado; pode causar travadinhas.' 'Optimizer tweak with no proven gain; may cause stutter.') 'Fix:BcdClock' }
        }
        if ((Get-RegValue $MM 'LargeSystemCache') -eq 1) { Add-Check 'warn' 'LargeSystemCache = 1' (T 'Feito para servidores: tira memória dos jogos.' 'Meant for servers: takes memory away from games.') 'Fix:Lsc' }
        if ((Get-RegValue $MM 'ClearPageFileAtShutdown') -eq 1) { Add-Check 'info' (T 'Desligamento lento (limpa o pagefile)' 'Slow shutdown (clears the pagefile)') '' 'Fix:ClearPf' }
        $sr = Get-RegValue $SP 'SystemResponsiveness'
        if ($null -ne $sr -and $sr -lt 10) { Add-Check 'warn' ((T 'SystemResponsiveness = {0}' 'SystemResponsiveness = {0}') -f $sr) (T 'Abaixo de 10 o Windows ignora e volta a usar 20.' 'Below 10 Windows ignores it and uses 20.') 'Fix:SysResp' }
        $ps = Get-RegValue 'HKLM:\SYSTEM\CurrentControlSet\Control\PriorityControl' 'Win32PrioritySeparation'
        if ($null -ne $ps -and @(2, 0x14, 0x16, 0x18, 0x1A, 0x24, 0x26, 0x28, 0x2A) -notcontains [int]$ps) { Add-Check 'warn' ('Win32PrioritySeparation = 0x{0:X}' -f [int]$ps) (T 'Valor fora do comum, deixado por algum otimizador.' 'Unusual value left by some optimizer.') 'Fix:PrioSep' }
        $mq = Get-RegValue 'HKLM:\SYSTEM\CurrentControlSet\Services\mouclass\Parameters' 'MouseDataQueueSize'
        $kq = Get-RegValue 'HKLM:\SYSTEM\CurrentControlSet\Services\kbdclass\Parameters' 'KeyboardDataQueueSize'
        if (($null -ne $mq -and $mq -lt 20) -or ($null -ne $kq -and $kq -lt 20)) { Add-Check 'warn' (T 'Fila do mouse/teclado muito curta' 'Mouse/keyboard queue too short') (T 'Pode perder cliques e teclas rápidas.' 'May drop fast clicks and keystrokes.') 'Fix:InputQueue' }
        $tl = Get-RegValue $gd 'TdrLevel'; $td = Get-RegValue $gd 'TdrDelay'
        if ($tl -eq 0 -or ($null -ne $td -and $td -gt 60)) { Add-Check 'warn' (T 'Recuperação da GPU desligada (TDR)' 'GPU recovery disabled (TDR)') (T 'Se o driver travar, o PC congela em vez de se recuperar.' 'If the driver hangs, the PC freezes instead of recovering.') 'Fix:Tdr' }
        if ((Get-RegValue $MM 'FeatureSettingsOverride') -eq 3) { Add-Check 'warn' (T 'Proteções Spectre/Meltdown desligadas' 'Spectre/Meltdown protections off') (T 'Ganho mínimo em CPUs atuais e risco real de segurança.' 'Minimal gain on current CPUs and real security risk.') 'Fix:Spectre' }

        Set-Status (T 'Energia e jogos...' 'Power and gaming...') 58
        $scheme = [regex]::Match((& powercfg.exe /getactivescheme 2>&1 | Out-String), $GuidRx).Value
        $cpuName = [string](Get-CimInstance -ClassName Win32_Processor | Select-Object -First 1).Name
        if ($scheme -eq 'a1841308-3541-4fab-bc81-f71556f20b4a') { Add-Check 'warn' (T 'Plano Economia de energia ativo' 'Power saver plan active') (T 'Segura a CPU e a GPU em jogos.' 'Holds back CPU and GPU in games.') 'PowerPlan' }
        $pmax = Get-PowerAc 'SUB_PROCESSOR' 'PROCTHROTTLEMAX'
        if ($null -ne $pmax -and $pmax -lt 100) { Add-Check 'warn' ((T 'CPU limitada a {0}% no plano de energia' 'CPU capped at {0}% in the power plan') -f $pmax) '' 'Fix:CpuMax' }
        if ($cpuName -match '(7900|7950|9900|9950)X3D' -and $scheme -eq '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c') { Add-Check 'warn' (T 'Ryzen X3D com Alto desempenho' 'Ryzen X3D on High performance') (T 'Nos X3D de 2 CCDs o Equilibrado deixa o driver da AMD mandar o jogo para o CCD com 3D V-Cache.' 'On dual-CCD X3D, Balanced lets the AMD driver send games to the 3D V-Cache CCD.') 'Fix:X3DPlan' }
        if ((Get-RegValue 'HKCU:\Software\Microsoft\GameBar' 'AutoGameModeEnabled') -eq 0) { Add-Check 'warn' (T 'Modo de Jogo desligado' 'Game Mode off') '' 'GameMode' }
        if ((Get-RegValue $gd 'HwSchMode') -eq 1) { Add-Check 'info' (T 'Agendamento de GPU por hardware desligado' 'Hardware GPU scheduling off') (T 'Necessário para o Frame Generation.' 'Required for Frame Generation.') 'Hags' }
        if ((Get-RegValue 'HKCU:\System\GameConfigStore' 'GameDVR_Enabled') -ne 0) { Add-Check 'info' (T 'Gravação em segundo plano do Xbox ligada' 'Xbox background recording on') '' 'GameBarOff' }
        try {
            $dg = Get-CimInstance -Namespace root\Microsoft\Windows\DeviceGuard -ClassName Win32_DeviceGuard -ErrorAction Stop
            if (@($dg.SecurityServicesRunning) -contains 2) { Add-Check 'info' (T 'Integridade de Memória (VBS/HVCI) ativa' 'Memory Integrity (VBS/HVCI) on') (T 'Custa de 5% a 10% em alguns jogos. Desligar é opcional: Desempenho > Isolamento de núcleo.' 'Costs 5% to 10% in some games. Turning it off is optional: Performance > Core isolation.') }
        } catch { }

        Set-Status (T 'Discos...' 'Drives...') 70
        $drv = Get-PSDrive -Name $env:SystemDrive.TrimEnd(':') -ErrorAction SilentlyContinue
        if ($drv) {
            $tot = $drv.Used + $drv.Free
            if ($drv.Free -lt 20GB -or ($tot -gt 0 -and $drv.Free / $tot -lt 0.10)) { Add-Check 'warn' ((T 'Pouco espaço no disco {0}' 'Low space on drive {0}') -f $env:SystemDrive) ((T '{0} livres de {1}. Use a aba Limpeza.' '{0} free of {1}. Use the Cleanup tab.') -f (Format-Size $drv.Free), (Format-Size $tot)) 'Tab:Clean' }
            else { Add-Check 'ok' ((T 'Espaço livre no disco {0} {1}' 'Free space on drive {0} {1}') -f $env:SystemDrive, (Format-Size $drv.Free)) }
        }
        $trim = (& fsutil.exe behavior query DisableDeleteNotify 2>&1 | Out-String)
        if ($trim -match 'NTFS\s+DisableDeleteNotify\s*=\s*1') { Add-Check 'warn' (T 'TRIM desligado' 'TRIM disabled') (T 'O SSD fica mais lento com o tempo.' 'The SSD gets slower over time.') 'Fix:Trim' }
        foreach ($pd in @(Get-PhysicalDisk -ErrorAction SilentlyContinue)) {
            if ([string]$pd.HealthStatus -ne 'Healthy') { Add-Check 'bad' ((T 'Disco com problema: {0}' 'Drive problem: {0}') -f $pd.FriendlyName) ((T 'Estado: {0}. Faça backup dos seus arquivos.' 'Status: {0}. Back up your files.') -f $pd.HealthStatus) }
            try { $rc = $pd | Get-StorageReliabilityCounter -ErrorAction Stop; if ($rc.Wear -ge 90) { Add-Check 'warn' ((T 'SSD no fim da vida útil: {0}' 'SSD near end of life: {0}') -f $pd.FriendlyName) ((T 'Desgaste: {0}%.' 'Wear: {0}%.') -f $rc.Wear) } } catch { }
        }

        Set-Status (T 'Hardware...' 'Hardware...') 82
        $laptop = [bool](Get-CimInstance -ClassName Win32_Battery -ErrorAction SilentlyContinue)
        $mods = @(Get-CimInstance -ClassName Win32_PhysicalMemory -ErrorAction SilentlyContinue)
        if (-not $laptop -and $mods.Count -eq 1) { Add-Check 'warn' (T 'Um pente de memória só' 'Single memory stick') (T 'Roda em single channel e perde FPS em muitos jogos. Dois pentes iguais rodam em dual channel.' 'Runs in single channel and loses FPS in many games. Two matching sticks run in dual channel.') }
        if (-not $laptop -and $mods.Count) {
            $sp0 = [int]($mods | Measure-Object -Property ConfiguredClockSpeed -Maximum).Maximum
            $type = [int]$mods[0].SMBIOSMemoryType
            if (($type -eq 26 -and $sp0 -gt 0 -and $sp0 -le 2400) -or ($type -eq 34 -and $sp0 -gt 0 -and $sp0 -le 4800)) {
                Add-Check 'warn' ((T 'Memória na velocidade básica ({0} MT/s)' 'Memory at base speed ({0} MT/s)') -f $sp0) (T 'Ative o XMP/EXPO na BIOS para a RAM rodar na velocidade da caixa.' 'Enable XMP/EXPO in the BIOS so RAM runs at its rated speed.')
            }
        }
        foreach ($l in @([SXNative]::Displays())) {
            $p = $l -split '\|'
            if ([int]$p[3] -gt [int]$p[2] + 1) { Add-Check 'warn' ((T 'Monitor a {0} Hz (aceita {1} Hz)' 'Monitor at {0} Hz (supports {1} Hz)') -f $p[2], $p[3]) (T 'Mude em Configurações > Sistema > Tela > Tela avançada.' 'Change it in Settings > System > Display > Advanced display.') 'Open:ms-settings:display-advanced' }
        }
        foreach ($v in @(Get-CimInstance -ClassName Win32_VideoController -ErrorAction SilentlyContinue)) {
            if ($v.Name -match 'Basic Display|B.sico|Basic Render') { Add-Check 'bad' (T 'Driver de vídeo não instalado' 'Graphics driver not installed') (T 'Instale o driver da NVIDIA, AMD ou Intel (aba Apps).' 'Install the NVIDIA, AMD or Intel driver (Apps tab).') 'Tab:Apps' }
            elseif ($v.Name -match 'NVIDIA|AMD|Radeon|Intel\(R\) Arc' -and $v.DriverDate -and ((Get-Date) - $v.DriverDate).TotalDays -gt 180) {
                Add-Check 'info' ((T 'Driver de vídeo com mais de 6 meses' 'Graphics driver older than 6 months')) ((T '{0}: driver de {1:d}.' '{0}: driver from {1:d}.') -f $v.Name, $v.DriverDate)
            }
        }

        Set-Status (T 'Sistema...' 'System...') 92
        $pending = (Test-Path -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') -or (Test-Path -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired')
        if ($pending) { Add-Check 'info' (T 'Reinício pendente' 'Restart pending') (T 'Uma atualização ou instalação espera o PC reiniciar.' 'An update or install is waiting for a restart.') }
        $up = (Get-Date) - (Get-CimInstance -ClassName Win32_OperatingSystem).LastBootUpTime
        if ($up.TotalDays -gt 7) { Add-Check 'info' ((T 'Ligado há {0} dias sem reiniciar' 'Running for {0} days without a restart') -f [int]$up.TotalDays) (T 'Reiniciar de vez em quando limpa a memória e aplica atualizações.' 'Restarting now and then clears memory and applies updates.') }
        $run = 0
        foreach ($rk in 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run', 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run') {
            $k = Get-Item -LiteralPath $rk -ErrorAction SilentlyContinue
            if ($k) { $run += @($k.GetValueNames() | Where-Object { $_ }).Count }
        }
        if ($run -gt 8) { Add-Check 'info' ((T '{0} programas abrem com o Windows' '{0} programs start with Windows') -f $run) (T 'Desative o que não usa no Gerenciador de Tarefas > Aplicativos de inicialização.' 'Disable what you do not use in Task Manager > Startup apps.') 'Open:taskmgr' }
        Set-Status (T 'Pronto' 'Done') 100
        $order = @{ bad = 0; warn = 1; info = 2; ok = 3 }
        $Res.Checks = @($Health | Sort-Object @{ Expression = { $order[$_.Sev] } })
    }

    $Fix = @{}
    $Fix['Fix:Firewall'] = { Set-NetFirewallProfile -All -Enabled True; Log (T 'Firewall ligado em todos os perfis' 'Firewall on for all profiles') 'OK' }
    $Fix['Fix:DefenderPolicy'] = {
        $dp = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows Defender'
        Remove-RegValue $dp 'DisableAntiSpyware'
        Remove-RegValue $dp 'DisableAntiVirus'
        foreach ($n in 'DisableRealtimeMonitoring', 'DisableBehaviorMonitoring', 'DisableOnAccessProtection', 'DisableScanOnRealtimeEnable', 'DisableIOAVProtection') { Remove-RegValue "$dp\Real-Time Protection" $n }
        $Flags.Reboot = $true
        Log (T 'Políticas que desligavam o Defender removidas. Se continuar desligado, ligue a Proteção em tempo real em Segurança do Windows.' 'Policies that disabled Defender removed. If it stays off, turn on Real-time protection in Windows Security.') 'OK'
    }
    $Fix['Fix:Uac'] = {
        $k = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System'
        Set-Reg $k 'EnableLUA' 1; Set-Reg $k 'ConsentPromptBehaviorAdmin' 5; Set-Reg $k 'PromptOnSecureDesktop' 1
        $Flags.Reboot = $true
        Log (T 'UAC no padrão do Windows (vale depois de reiniciar)' 'UAC back to Windows default (after restart)') 'OK'
    }
    $Fix['Fix:Services'] = {
        foreach ($k in $SvcDefaults.Keys) {
            if ((Get-RegValue "HKLM:\SYSTEM\CurrentControlSet\Services\$k" 'Start') -ne 4) { continue }
            Save-SvcUndo $k
            try { Set-ItemProperty -LiteralPath "HKLM:\SYSTEM\CurrentControlSet\Services\$k" -Name Start -Value ([int]$SvcDefaults[$k]) -ErrorAction Stop; Log ((T 'Serviço reativado: {0}' 'Service re-enabled: {0}') -f $k) 'OK' }
            catch { Log ('{0}: {1}' -f $k, $_.Exception.Message) 'WARN' }
        }
        $Flags.Reboot = $true
    }
    $Fix['Fix:Hosts'] = {
        $hf = "$env:WINDIR\System32\drivers\etc\hosts"
        $bak = "$hf.sxbak-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
        Copy-Item -LiteralPath $hf -Destination $bak -Force
        $rx = '(microsoft|windows|msftncsi|msedge|live\.com|xbox|office|bing|skype|msn\.com|s-microsoft|windowsupdate|login\.live)'
        $keep = @(Get-Content -LiteralPath $hf | Where-Object { -not ($_ -match '^\s*[^#\s]' -and $_ -match $rx) })
        [IO.File]::WriteAllLines($hf, [string[]]$keep, (New-Object System.Text.UTF8Encoding $false))
        $ErrorActionPreference = 'Continue'; & ipconfig.exe /flushdns 2>&1 | Out-Null
        Log ((T 'Bloqueios da Microsoft removidos do hosts (cópia em {0})' 'Microsoft blocks removed from hosts (backup at {0})') -f $bak) 'OK'
    }
    $Fix['Fix:BcdClock'] = {
        $ErrorActionPreference = 'Continue'
        $cur = (& bcdedit.exe /enum '{current}' 2>&1 | Out-String)
        foreach ($n in 'useplatformclock', 'tscsyncpolicy') {
            $old = [regex]::Match($cur, "(?im)^\s*$n\s+(\S+)").Groups[1].Value
            if (-not $old) { continue }
            Add-Undo "bcd|$n" @{ T = 'bcd'; Name = $n; Old = $old }
            & bcdedit.exe /deletevalue $n 2>&1 | Out-Null
            Log ((T 'bcdedit: {0} removido (padrão do Windows)' 'bcdedit: {0} removed (Windows default)') -f $n) 'OK'
        }
        $Flags.Reboot = $true
    }
    $Fix['Fix:Lsc'] = { Set-Reg $MM 'LargeSystemCache' 0; $Flags.Reboot = $true; Log 'LargeSystemCache = 0' 'OK' }
    $Fix['Fix:ClearPf'] = { Set-Reg $MM 'ClearPageFileAtShutdown' 0; Log 'ClearPageFileAtShutdown = 0' 'OK' }
    $Fix['Fix:SysResp'] = { Set-Reg $SP 'SystemResponsiveness' 10; Log 'SystemResponsiveness = 10' 'OK' }
    $Fix['Fix:PrioSep'] = { Set-Reg 'HKLM:\SYSTEM\CurrentControlSet\Control\PriorityControl' 'Win32PrioritySeparation' 38; Log 'Win32PrioritySeparation = 0x26' 'OK' }
    $Fix['Fix:InputQueue'] = {
        Remove-RegValue 'HKLM:\SYSTEM\CurrentControlSet\Services\mouclass\Parameters' 'MouseDataQueueSize'
        Remove-RegValue 'HKLM:\SYSTEM\CurrentControlSet\Services\kbdclass\Parameters' 'KeyboardDataQueueSize'
        $Flags.Reboot = $true
        Log (T 'Filas do mouse e teclado no padrão (100)' 'Mouse and keyboard queues back to default (100)') 'OK'
    }
    $Fix['Fix:Tdr'] = {
        Remove-RegValue 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' 'TdrLevel'
        Remove-RegValue 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' 'TdrDelay'
        $Flags.Reboot = $true
        Log (T 'Recuperação da GPU no padrão do Windows' 'GPU recovery back to Windows default') 'OK'
    }
    $Fix['Fix:Spectre'] = {
        Remove-RegValue $MM 'FeatureSettingsOverride'
        Remove-RegValue $MM 'FeatureSettingsOverrideMask'
        $Flags.Reboot = $true
        Log (T 'Proteções da CPU no padrão do Windows' 'CPU protections back to Windows default') 'OK'
    }
    $Fix['Fix:StorePolicy'] = {
        Remove-RegValue 'HKLM:\SOFTWARE\Policies\Microsoft\WindowsStore' 'RemoveWindowsStore'
        Remove-RegValue 'HKLM:\SOFTWARE\Policies\Microsoft\WindowsStore' 'DisableStoreApps'
        Log (T 'Microsoft Store liberada' 'Microsoft Store unblocked') 'OK'
    }
    $Fix['Fix:WuPolicy'] = {
        $wp = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'
        foreach ($n in 'DisableWindowsUpdateAccess', 'DoNotConnectToWindowsUpdateInternetLocations', 'SetDisableUXWUAccess', 'WUServer', 'WUStatusServer') { Remove-RegValue $wp $n }
        Remove-RegValue "$wp\AU" 'UseWUServer'
        Set-Reg "$wp\AU" 'NoAutoUpdate' 0
        Set-Reg "$wp\AU" 'AUOptions' 2
        if ((Get-RegValue 'HKLM:\SYSTEM\CurrentControlSet\Services\wuauserv' 'Start') -eq 4) { Save-SvcUndo 'wuauserv'; & sc.exe config wuauserv start= demand | Out-Null }
        Log (T 'Windows Update liberado no modo manual (avisa e você instala quando quiser)' 'Windows Update unblocked in manual mode (notifies, you install when you want)') 'OK'
    }
    $Fix['Fix:CpuMax'] = {
        $ErrorActionPreference = 'Continue'
        & powercfg.exe /setacvalueindex scheme_current sub_processor PROCTHROTTLEMAX 100 2>&1 | Out-Null
        & powercfg.exe /setactive scheme_current 2>&1 | Out-Null
        Log (T 'CPU liberada para 100% na tomada' 'CPU allowed up to 100% when plugged in') 'OK'
    }
    $Fix['Fix:Trim'] = { $ErrorActionPreference = 'Continue'; & fsutil.exe behavior set DisableDeleteNotify 0 2>&1 | Out-Null; Log (T 'TRIM ligado' 'TRIM enabled') 'OK' }
    $Fix['Fix:X3DPlan'] = {
        $ErrorActionPreference = 'Continue'
        $cur = [regex]::Match((& powercfg.exe /getactivescheme | Out-String), $GuidRx).Value
        if ($cur) { Add-Undo 'power' @{ T = 'power'; Scheme = $cur; Hibernate = $false } }
        & powercfg.exe /setactive 381b4222-f694-41f0-9685-ff5bb260df2e 2>&1 | Out-Null
        Log (T 'Plano Equilibrado ativo (recomendado pela AMD para X3D de 2 CCDs)' 'Balanced plan active (AMD recommendation for dual-CCD X3D)') 'OK'
    }

    # ------------------------------- informacoes do PC -------------------------------
    function Get-HwInfo {
        $ErrorActionPreference = 'Continue'
        $rows = New-Object System.Collections.Generic.List[object]
        $add = { param($k, $v) if ($v) { $rows.Add([pscustomobject]@{ K = $k; V = [string]$v }) } }
        $cpu = Get-CimInstance -ClassName Win32_Processor | Select-Object -First 1
        if ($cpu) { & $add 'CPU' ('{0}  |  {1} {2} / {3} threads' -f $cpu.Name.Trim(), $cpu.NumberOfCores, (T 'núcleos' 'cores'), $cpu.NumberOfLogicalProcessors) }
        $gpus = @()
        $cls = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}'
        foreach ($v in @(Get-CimInstance -ClassName Win32_VideoController | Where-Object { $_.Name -notmatch 'Remote|Virtual|Parsec|Meta|Citrix|Mirage' })) {
            $vram = $null
            foreach ($sub in @(Get-ChildItem -LiteralPath $cls -ErrorAction SilentlyContinue | Where-Object { $_.PSChildName -match '^\d{4}$' })) {
                if ([string]$sub.GetValue('DriverDesc') -eq $v.Name) {
                    $q = $sub.GetValue('HardwareInformation.qwMemorySize')
                    if ($q) { $vram = [double]$q } else { $q = $sub.GetValue('HardwareInformation.MemorySize'); if ($q -is [byte[]]) { $vram = [double][BitConverter]::ToUInt32($q, 0) } elseif ($q) { $vram = [double]$q } }
                    break
                }
            }
            $drv = [string]$v.DriverVersion
            if ($v.Name -match 'NVIDIA') { $dg = $drv -replace '\D', ''; if ($dg.Length -ge 5) { $d5 = $dg.Substring($dg.Length - 5); $drv = '{0}.{1}' -f $d5.Substring(0, 3), $d5.Substring(3) } }
            $date = if ($v.DriverDate) { ' ({0:d})' -f $v.DriverDate } else { '' }
            $gpus += ('{0}{1}  |  driver {2}{3}' -f $v.Name, $(if ($vram) { ' {0:N0} GB' -f ($vram / 1GB) } else { '' }), $drv, $date)
        }
        & $add 'GPU' ($gpus -join "`n")
        $mods = @(Get-CimInstance -ClassName Win32_PhysicalMemory -ErrorAction SilentlyContinue)
        $tot = (Get-CimInstance -ClassName Win32_ComputerSystem).TotalPhysicalMemory
        $type = switch ([int]$(if ($mods) { $mods[0].SMBIOSMemoryType } else { 0 })) { 26 { 'DDR4' } 34 { 'DDR5' } 24 { 'DDR3' } 35 { 'LPDDR5' } 30 { 'LPDDR4' } default { '' } }
        $speed = [int]($mods | Measure-Object -Property ConfiguredClockSpeed -Maximum).Maximum
        $sticks = ($mods | ForEach-Object { '{0:N0}' -f ($_.Capacity / 1GB) }) -join ' + '
        & $add 'RAM' ('{0:N0} GB {1}{2}  |  {3} {4} ({5} GB)' -f ($tot / 1GB), $type, $(if ($speed) { " $speed MT/s" } else { '' }), $mods.Count, (T 'pente(s)' 'stick(s)'), $sticks)
        $bb = Get-CimInstance -ClassName Win32_BaseBoard -ErrorAction SilentlyContinue
        $bios = Get-CimInstance -ClassName Win32_BIOS -ErrorAction SilentlyContinue
        if ($bb) { & $add (T 'Placa-mãe' 'Motherboard') ('{0} {1}  |  BIOS {2}{3}' -f $bb.Manufacturer, $bb.Product, $bios.SMBIOSBIOSVersion, $(if ($bios.ReleaseDate) { ' ({0:d})' -f $bios.ReleaseDate } else { '' })) }
        $disks = foreach ($pd in @(Get-PhysicalDisk -ErrorAction SilentlyContinue | Sort-Object DeviceId)) { '{0}  |  {1} {2}  |  {3}' -f $pd.FriendlyName, $pd.BusType, $pd.MediaType, (Format-Size $pd.Size) }
        & $add (T 'Discos' 'Drives') (@($disks) -join "`n")
        $mon = foreach ($l in @([SXNative]::Displays())) { $p = $l -split '\|'; '{0}x{1}  |  {2} Hz{3}' -f $p[0], $p[1], $p[2], $(if ([int]$p[3] -gt [int]$p[2] + 1) { (T ' (aceita {0} Hz)' ' (supports {0} Hz)') -f $p[3] } else { '' }) }
        & $add (T 'Monitor' 'Display') (@($mon) -join "`n")
        $cv = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
        $os = Get-CimInstance -ClassName Win32_OperatingSystem
        & $add 'Windows' ('{0} {1}  |  build {2}.{3}' -f ($os.Caption -replace '^Microsoft ', ''), $cv.DisplayVersion, $cv.CurrentBuild, $cv.UBR)
        $nets = foreach ($n in @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Up' })) { '{0}  |  {1}' -f $n.InterfaceDescription, $n.LinkSpeed }
        & $add (T 'Rede' 'Network') (@($nets) -join "`n")
        $Res.Hw = $rows.ToArray()
        $Res.Flags = @{ Laptop = [bool](Get-CimInstance -ClassName Win32_Battery -ErrorAction SilentlyContinue); RamGB = $RamGB }
    }

    # ------------------------------- execucao -------------------------------
    try {
        switch ($Mode) {
            'status' {
                $states = @{}
                $n = 0
                foreach ($it in $Catalog) {
                    $n++
                    if ($it.Live) { continue }
                    $Res.Progress = [int](100 * $n / $Catalog.Count)
                    $states[$it.Id] = Get-TweakState $it (Get-ItemChoice $it $Cfg.Choices)
                }
                $Res.States = $states
            }
            'hw' { Get-HwInfo }
            'apps' {
                $names = @(Get-InstalledNames)
                $st = @{}
                $apps = @(Get-SXApps)
                foreach ($a in $apps) { $st[$a.Id] = Get-AppInstallState $a $names }
                $Res.Apps = $st
                $Res.AppUpd = $null
                if (@($apps | Where-Object { $_.Pkgs -and $st[$_.Id] -eq 'yes' }).Count) {
                    $lines = Get-WingetUpgrades
                    if ($null -ne $lines) {
                        $upd = @{}
                        foreach ($a in $apps) { if ($a.Pkgs -and $st[$a.Id] -eq 'yes') { $upd[$a.Id] = Test-AppUpgrade $a $lines } }
                        $Res.AppUpd = $upd
                    }
                }
            }
            'appx' {
                $names = @()
                try { $names = @(Get-AppxPackage -AllUsers -ErrorAction Stop | ForEach-Object { $_.Name }) } catch { $names = @(Get-AppxPackage -ErrorAction SilentlyContinue | ForEach-Object { $_.Name }) }
                $Res.Appx = @($names | Select-Object -Unique)
            }
            'analyze' { Invoke-Analyze }
            'health' { Invoke-HealthScan }
            'dnstest' { $Res.Dns = @(Test-DnsAll); $Res.CurrentDns = @(Get-CurrentDns) }
            'net' { Test-Connection2 }
            'ram' { $Res.Ram = Get-MemSnapshot }
            'run' {
                $tail = 'OptimizeDrive', 'Clean', 'RamClean', 'Repair', 'WuScan', 'Revert'
                $order = @($Ids | Where-Object { $_ -eq 'RestorePoint' }) + @($Ids | Where-Object { $_ -like 'Inst:*' }) + @($Ids | Where-Object { $_ -like 'Remove*' }) +
                         @($Ids | Where-Object { $_ -ne 'RestorePoint' -and $_ -notlike 'Inst:*' -and $_ -notlike 'Remove*' -and $tail -notcontains $_ }) +
                         @($tail | Where-Object { $Ids -contains $_ })
                $names = @{
                    RestorePoint = T 'Ponto de restauração' 'Restore point'; Clean = T 'Limpeza' 'Cleanup'; RamClean = T 'Limpar memória RAM' 'Clear RAM'
                    Repair = T 'Reparar o Windows (DISM + SFC)' 'Repair Windows (DISM + SFC)'; Revert = T 'Desfazer ajustes' 'Undo changes'
                    RemoveAppx = T 'Remover apps' 'Remove apps'; RemoveOneDrive = T 'Remover OneDrive' 'Remove OneDrive'; RestartExplorer = T 'Reiniciar o Explorer' 'Restart Explorer'
                    Wallpaper = T 'Wallpaper e cor' 'Wallpaper and color'; DnsReset = T 'DNS automático (DHCP)' 'Automatic DNS (DHCP)'
                    Accent = T 'Cor no Windows' 'Color in Windows'; AccentReset = T 'Cor padrão do Windows' 'Windows default color'
                    WuScan = T 'Procurar atualizações do Windows' 'Check for Windows updates'
                }
                foreach ($a in (Get-SXApps)) { $names["Inst:$($a.Id)"] = (T 'Instalar {0}' 'Install {0}') -f $a.Name }
                foreach ($it in $Catalog) { $names[$it.Id] = Get-Tx $it.Title }
                $total = $order.Count
                Log ('{0}: {1} {2}' -f $Cfg.Title, $total, (T 'itens' 'items')) 'STEP'
                for ($i = 0; $i -lt $total; $i++) {
                    $id = $order[$i]
                    $name = if ($names.ContainsKey($id)) { $names[$id] } else { $id }
                    if ($tail -contains $id -and $Flags.Explorer) { try { Restart-Shell } catch { Log "Explorer: $($_.Exception.Message)" 'WARN' } }
                    $Run.Base = '[{0}/{1}] {2}' -f ($i + 1), $total, $name
                    $Res.Status = $Run.Base
                    Log $name 'STEP'
                    try {
                        if ($id -like 'Inst:*') {
                            $app = Get-SXApps | Where-Object { $_.Id -eq $id.Substring(5) } | Select-Object -First 1
                            foreach ($pkg in @($app.Pkgs)) { Install-WingetPkg $pkg }
                        }
                        elseif ($Fix.ContainsKey($id)) { & $Fix[$id] }
                        elseif ($ById.ContainsKey($id)) { Invoke-Tweak $ById[$id] }
                        else {
                            switch ($id) {
                                'RestorePoint' {
                                    Log (T 'Criando ponto de restauração (pode levar até 1 minuto)...' 'Creating a restore point (may take up to 1 minute)...')
                                    try { Enable-ComputerRestore -Drive "$env:SystemDrive\" } catch { }
                                    Set-Reg 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore' 'SystemRestorePointCreationFrequency' 0
                                    try { Checkpoint-Computer -Description 'SXTh3us Tweaks' -RestorePointType 'MODIFY_SETTINGS'; Log (T 'Ponto de restauração criado' 'Restore point created') 'OK' }
                                    catch { Log ((T 'Não foi possível criar o ponto de restauração: {0}' 'Could not create the restore point: {0}') -f $_.Exception.Message) 'WARN' }
                                }
                                'RemoveAppx' { Invoke-RemoveAppx }
                                'RemoveOneDrive' { Invoke-RemoveOneDrive }
                                'Clean' { Invoke-Clean }
                                'RamClean' { Invoke-RamClean }
                                'RestartExplorer' { Restart-Shell }
                                'Wallpaper' { Invoke-Wallpaper }
                                'Accent' { Set-WindowsAccent ([int]$Cfg.Hue) ([bool]$Cfg.AccentBar) ([bool]$Cfg.AccentTitle) }
                                'AccentReset' { Reset-WindowsAccent }
                                'WuScan' {
                                    Log (T 'Procurando atualizações do Windows (sem drivers)...' 'Checking for Windows updates (no drivers)...')
                                    try {
                                        $wus = New-Object -ComObject Microsoft.Update.Session
                                        $wus.ClientApplicationID = 'SXTh3us Tweaks'
                                        $found = $wus.CreateUpdateSearcher().Search("IsInstalled=0 and IsHidden=0 and Type='Software'").Updates
                                        $Res.WuPending = [int]$found.Count
                                        if ($found.Count -eq 0) { Log (T 'Windows atualizado' 'Windows is up to date') 'OK' }
                                        else {
                                            for ($k = 0; $k -lt [Math]::Min([int]$found.Count, 10); $k++) { Log ('  ' + $found.Item($k).Title) }
                                            Log ((T '{0} atualizações disponíveis: o Windows Update abre no fim para instalar.' '{0} updates available: Windows Update opens at the end to install them.') -f $found.Count) 'OK'
                                        }
                                    } catch {
                                        $Res.WuPending = -1
                                        Log ((T 'Não deu para procurar atualizações: {0}' 'Could not check for updates: {0}') -f $_.Exception.Message) 'WARN'
                                    }
                                }
                                'DnsReset' {
                                    foreach ($n in (Get-ActiveNics)) {
                                        Add-Undo "dns|$($n.Name)" @{ T = 'dns'; Alias = $n.Name; Static = @(Get-StaticDns $n) }
                                        Set-DnsClientServerAddress -InterfaceIndex $n.ifIndex -ResetServerAddresses
                                        Log ((T '{0}: DNS automático (do roteador)' '{0}: automatic DNS (from the router)') -f $n.Name) 'OK'
                                    }
                                    Clear-DnsClientCache
                                }
                                'Repair' {
                                    Log (T 'DISM /RestoreHealth: verificando e reparando a imagem do Windows (usa o Windows Update)...' 'DISM /RestoreHealth: checking and repairing the Windows image (uses Windows Update)...')
                                    $c1 = Invoke-Logged 'dism.exe' '/Online /Cleanup-Image /RestoreHealth' 'DISM'
                                    if ($c1 -eq 0) { Log (T 'DISM concluído: imagem do Windows íntegra' 'DISM done: Windows image is healthy') 'OK' }
                                    elseif ($c1 -eq 3010) { Log (T 'DISM concluído: reinicie para finalizar o reparo' 'DISM done: restart to finish the repair') 'OK'; $Flags.Reboot = $true }
                                    else { Log ('DISM: {0} (0x{0:X8})' -f $c1) 'ERRO' }
                                    Log (T 'sfc /scannow: verificando os arquivos protegidos do sistema...' 'sfc /scannow: checking protected system files...')
                                    $c2 = Invoke-Logged 'sfc.exe' '/scannow' 'SFC' -Unicode
                                    if ($c2 -eq 0) { Log (T 'SFC concluído' 'SFC done') 'OK' }
                                    else { Log ((T 'SFC terminou com código {0}: veja as mensagens acima (detalhes em C:\Windows\Logs\CBS\CBS.log)' 'SFC ended with code {0}: see the messages above (details in C:\Windows\Logs\CBS\CBS.log)') -f $c2) 'WARN' }
                                }
                                'Revert' {
                                    $Run.Journal = $false
                                    $files = @(Get-ChildItem -LiteralPath $Cfg.UndoDir -Filter '*.json' -File -ErrorAction SilentlyContinue | Sort-Object Name -Descending)
                                    if ($files.Count -eq 0) { Log (T 'Nada para desfazer: nenhuma alteração do SXTh3us registrada neste PC.' 'Nothing to undo: no SXTh3us changes recorded on this PC.') 'WARN'; break }
                                    $done = Join-Path $Cfg.UndoDir 'desfeitos'
                                    New-Item -ItemType Directory -Force -Path $done | Out-Null
                                    foreach ($f in $files) {
                                        $entries = @(Get-Content -LiteralPath $f.FullName -Raw -Encoding UTF8 | ConvertFrom-Json)
                                        Log ((T 'Desfazendo {0} ({1} itens)...' 'Undoing {0} ({1} items)...') -f $f.BaseName, $entries.Count)
                                        $fail = 0
                                        for ($j = $entries.Count - 1; $j -ge 0; $j--) {
                                            try { Restore-Entry $entries[$j] }
                                            catch { $fail++; Log ('{0} {1}: {2}' -f $entries[$j].T, $(if ($entries[$j].Name) { $entries[$j].Name } else { $entries[$j].Path }), $_.Exception.Message) 'WARN' }
                                        }
                                        Move-Item -LiteralPath $f.FullName -Destination (Join-Path $done $f.Name) -Force
                                        if ($fail -eq 0) { Log ((T '{0} desfeito' '{0} undone') -f $f.BaseName) 'OK' } else { Log ((T '{0} desfeito com {1} avisos' '{0} undone with {1} warnings') -f $f.BaseName, $fail) 'WARN' }
                                    }
                                    $mouse = Get-ItemProperty -LiteralPath 'HKCU:\Control Panel\Mouse' -ErrorAction SilentlyContinue
                                    if ($mouse) { [SXNative]::SetMouseAccel([int]$mouse.MouseThreshold1, [int]$mouse.MouseThreshold2, [int]$mouse.MouseSpeed) }
                                    [SXNative]::Broadcast('ImmersiveColorSet')
                                    $Flags.Explorer = $true
                                    $Flags.Reboot = $true
                                    Log (T 'Apps removidos e arquivos apagados na limpeza não voltam. Os efeitos visuais voltam por completo depois de sair e entrar de novo.' 'Removed apps and cleaned files do not come back. Visual effects fully return after signing out and in again.')
                                }
                                default { Log ((T 'Item desconhecido: {0}' 'Unknown item: {0}') -f $id) 'WARN' }
                            }
                        }
                    } catch { Log ('{0}: {1}' -f $name, $_.Exception.Message) 'ERRO' }
                    Save-Journal
                    $next = if ($i + 1 -lt $total) { $order[$i + 1] } else { '' }
                    if ($Flags.Nic -and $next -ne 'NicPower') { try { Restart-Eth } catch { Log ((T 'Rede: {0}' 'Network: {0}') -f $_.Exception.Message) 'ERRO' } }
                    $Res.Progress = [int](100 * ($i + 1) / $total)
                }
                if ($Flags.Explorer) { try { Restart-Shell } catch { Log "Explorer: $($_.Exception.Message)" 'WARN' } }
                Log ((T 'Fim: {0} OK | {1} avisos | {2} erros' 'Done: {0} OK | {1} warnings | {2} errors') -f $Stats.OK, $Stats.WARN, $Stats.ERRO) 'STEP'
                if ($Undo.Count -gt 0) { Log ((T 'Valores anteriores salvos para o Desfazer: {0}' 'Previous values saved for Undo: {0}') -f $Cfg.JournalFile) }
                Log ((T 'Log desta execução: {0}' 'Log of this run: {0}') -f $Cfg.LogFile)
                if ($Flags.Reboot) { Log (T 'Reinicie o PC para ativar tudo.' 'Restart the PC to activate everything.') 'NOTE' }
            }
        }
    } catch {
        Log ((T 'Falha geral: {0}' 'General failure: {0}') -f $_.Exception.Message) 'ERRO'
        if ($Mode -eq 'run') { Save-Journal }
    } finally {
        $Res.Reboot = $Flags.Reboot
        $Res.Stats = $Stats.Clone()
        $Res.Done = $true
    }
}

# =============================== INTERFACE (XAML) ===============================
function X([string]$pt, [string]$en) { [System.Security.SecurityElement]::Escape((T $pt $en)) }
function ConvertTo-XamlText([string]$Text) { [System.Security.SecurityElement]::Escape($Text) }

$TabDefs = @(
    @{ Id = 'Home'; Icon = '&#xE80F;'; Nav = 'Início', 'Home'; Sub = 'Escolha o modo e clique em Aplicar.', 'Pick a mode and click Apply.' }
    @{ Id = 'Perf'; Grp = 'Otimização', 'Optimization'; Icon = '&#xE945;'; Nav = 'Desempenho', 'Performance'; Sub = 'Energia, CPU, GPU, memória e disco para jogos, edição de vídeo e OBS.', 'Power, CPU, GPU, memory and disk for games, video editing and OBS.' }
    @{ Id = 'Privacy'; Icon = '&#xE72E;'; Nav = 'Privacidade', 'Privacy'; Sub = 'Telemetria do Windows, de apps e navegadores, anúncios, IA e serviços sem uso.', 'Telemetry from Windows, apps and browsers, ads, AI and unused services.' }
    @{ Id = 'Interface'; Icon = '&#xE7F4;'; Nav = 'Interface', 'Interface'; Sub = 'Iniciar, barra de tarefas, Explorador, notificações, efeitos e Windows Update.', 'Start, taskbar, File Explorer, notifications, effects and Windows Update.' }
    @{ Id = 'Net'; Icon = '&#xE839;'; Nav = 'Rede e input', 'Network and input'; Sub = 'Rede, DNS, testes de conexão, mouse e teclado.', 'Network, DNS, connection tests, mouse and keyboard.' }
    @{ Id = 'Theme'; Grp = 'Personalização', 'Personalization'; Icon = '&#xE790;'; Nav = 'Tema', 'Theme'; Sub = 'Cores, modo claro ou escuro e wallpaper gerado no seu PC. Muda o Windows na hora.', 'Colors, light or dark mode and a wallpaper generated on your PC. Changes Windows instantly.' }
    @{ Id = 'Apps'; Grp = 'Sistema', 'System'; Icon = '&#xE71D;'; Nav = 'Apps', 'Apps'; Sub = 'Instale programas com um clique ou remova o que veio de fábrica.', 'Install programs with one click or remove what came preinstalled.' }
    @{ Id = 'Clean'; Icon = '&#xE74D;'; Nav = 'Limpeza', 'Cleanup'; Sub = 'O Limpar tudo usa só itens seguros: nada de histórico, cookies ou senhas.', 'Clean all only uses safe items: no history, cookies or passwords.' }
    @{ Id = 'Health'; Icon = '&#xE95E;'; Nav = 'Saúde', 'Health'; Sub = 'Problemas de segurança, ajustes ruins de outros otimizadores e configurações que tiram desempenho. Nada muda até você clicar em Corrigir.', 'Security problems, bad tweaks from other optimizers and settings that cost performance. Nothing changes until you click Fix.' }
    @{ Id = 'Tools'; Icon = '&#xE90F;'; Nav = 'Ferramentas', 'Tools'; Sub = 'Memória RAM, Explorer, disco, reparo do Windows, conta e Desfazer.', 'RAM, Explorer, disk, Windows repair, account and Undo.' }
    @{ Id = 'About'; Icon = '&#xE946;'; Nav = 'Sobre', 'About'; Sub = 'O que é o projeto, onde ficam os arquivos e licença.', 'What the project is, where files are kept and license.' }
)
$ModeDefs = @(
    @{ Lvl = 1; Name = 'Seguro', 'Safe'; Desc = 'Telemetria, anúncios, energia, Modo de Jogo, rede, mouse e limpeza de temporários.', 'Telemetry, ads, power, Game Mode, network, mouse and temp file cleanup.' }
    @{ Lvl = 2; Name = 'Balanceado', 'Balanced'; Desc = 'Seguro + Superfetch, apps em segundo plano, Iniciar limpo, navegadores, remoção de apps de fábrica e limpeza do sistema. Sem mexer em segurança.', 'Safe + Superfetch, background apps, clean Start, browsers, preinstalled app removal and system cleanup. No security changes.' }
    @{ Lvl = 3; Name = 'Completo', 'Full'; Desc = 'Balanceado + isolamento de núcleo desligado, Windows Update manual, DNS mais rápido, OneDrive removido, disco otimizado e busca de atualizações.', 'Balanced + core isolation off, manual Windows Update, fastest DNS, OneDrive removed, drive optimized and update check.' }
)
# extras que os modos marcam junto com os ajustes (a Lixeira fica de fora: so no "Limpar tudo")
$ModeClean = @{
    1 = @('Temp', 'Thumbs', 'ErrorReports', 'Dumps')
    2 = @('Temp', 'WuCache', 'DeliveryOpt', 'Prefetch', 'Thumbs', 'ErrorReports', 'Dumps', 'Logs')
    3 = @('Temp', 'WuCache', 'DeliveryOpt', 'Prefetch', 'Thumbs', 'ErrorReports', 'Dumps', 'Logs', 'Components')
}
# itens "na hora" que os modos ligam (nivel minimo); os mesmos que o autounattend aplica
$ModeLive = [ordered]@{ FileExt = 1; ClassicMenu = 2 }
$LevelInfo = @{
    1 = @('Seguro', 'Safe', '#7FD1A6'); 2 = @('Balanceado', 'Balanced', '#8FB3E8'); 3 = @('Completo', 'Full', '#E3BC6E'); 0 = @('Opcional', 'Optional', '#7D838C')
}
$BadgeColors = @{ 'REINICIAR' = @('#1D1F23', '#8B9099', 'REINICIAR', 'RESTART'); 'MANUAL' = @('#1D1F23', '#8B9099', 'MANUAL', 'MANUAL') }
# risco de cada ajuste: 1 baixo, 2 medio, 3 alto + o que pode acontecer (aparece no card)
$RiskInfo = @{
    1 = @('RISCO BAIXO', 'LOW RISK', '#1A1F1C', '#8FCFAE', 'Nada quebra. Dá para desfazer a qualquer momento.', 'Nothing breaks. It can be undone at any time.')
    2 = @('RISCO MÉDIO', 'MEDIUM RISK', '#2A2417', '#E3BC6E', 'Muda algo que você pode notar no dia a dia. Leia o aviso do card.', 'Changes something you may notice day to day. Read the card note.')
    3 = @('RISCO ALTO', 'HIGH RISK', '#2D1B19', '#F0907F', 'Reduz a proteção do Windows ou pode impedir algum jogo ou app de funcionar.', 'Lowers Windows protection or may stop some game or app from working.')
}
$SXRisk = @{
    PowerPlan         = @(2, 'Mais consumo de energia e calor, e o PC não suspende sozinho. Em notebook, só muda o que vale na tomada.', 'More power use and heat, and the PC does not sleep on its own. On laptops, only plugged-in settings change.')
    PowerThrottling   = @(1, 'Em notebook, apps em segundo plano gastam mais bateria.', 'On laptops, background apps use more battery.')
    ForegroundBoost   = @(1, 'Downloads e renderizações em segundo plano ficam um pouco mais lentos enquanto você usa outro app.', 'Background downloads and renders get a bit slower while you use another app.')
    Hags              = @(1, 'Com placa ou driver muito antigos, pode causar travadinhas. Se notar, desligue.', 'With a very old card or driver, it may cause stutter. If you notice it, turn it off.')
    GameMode          = @(1)
    GameBarOff        = @(1, 'A gravação de clipes pela Game Bar para de funcionar (OBS, NVIDIA e AMD continuam).', 'Game Bar clip recording stops working (OBS, NVIDIA and AMD still work).')
    WindowedGames     = @(1, 'Raramente, um jogo antigo fica com tela preta em janela. Dá para desligar por jogo em Configurações > Tela > Gráficos.', 'Rarely, an old game shows a black screen in windowed mode. It can be turned off per game in Settings > Display > Graphics.')
    Pagefile          = @(1, 'Ocupa de 16 a 32 GB fixos no disco do sistema.', 'Takes a fixed 16 to 32 GB on the system drive.')
    SysMain           = @(2, 'Em HD (disco mecânico), os programas demoram mais para abrir.', 'On an HDD (spinning disk), programs take longer to open.')
    MemCompression    = @(2, 'Com pouca RAM livre, o Windows usa mais o disco e pode engasgar.', 'With little free RAM, Windows uses the disk more and may stutter.')
    OptimizeDrive     = @(1)
    Vbs               = @(3, 'Tira uma camada de proteção do Windows contra malware. Alguns anti-cheats podem pedir para religar.', 'Removes a layer of Windows protection against malware. Some anti-cheats may ask you to turn it back on.')
    Telemetry         = @(1, 'O programa Windows Insider exige os dados de diagnóstico opcionais.', 'The Windows Insider program requires optional diagnostic data.')
    TelemetryTasks    = @(1)
    SvcTelemetry      = @(1, 'O programa Windows Insider exige esse serviço ligado.', 'The Windows Insider program requires this service on.')
    Ads               = @(1)
    AiOff             = @(1, 'Copilot, Recall e as funções de IA do Paint e do Bloco de Notas somem.', 'Copilot, Recall and the AI features in Paint and Notepad go away.')
    Widgets           = @(1)
    WebSearchOff      = @(1, 'A pesquisa do Iniciar deixa de mostrar resultados da internet.', 'Start search stops showing web results.')
    Privacy           = @(2, 'Apps da Store que usam localização, contatos ou calendário (ex.: Clima, Mapas) perdem esse acesso.', 'Store apps that use location, contacts or calendar (e.g. Weather, Maps) lose that access.')
    BackgroundApps    = @(2, 'Apps da Store (ex.: WhatsApp da Store) podem parar de avisar mensagens com a janela fechada.', 'Store apps (e.g. WhatsApp from the Store) may stop notifying messages while closed.')
    EdgeTelemetry     = @(1, 'O Edge passa a mostrar "Gerenciado pela organização".', 'Edge starts showing "Managed by your organization".')
    EdgeLite          = @(1, 'O Edge abre um pouco mais devagar e perde a barra lateral e as compras.', 'Edge opens a bit slower and loses the sidebar and shopping features.')
    ChromeTelemetry   = @(1, 'O Chrome passa a mostrar "Gerenciado pela organização".', 'Chrome starts showing "Managed by your organization".')
    BraveTelemetry    = @(1, 'O Brave passa a mostrar "Gerenciado pela organização".', 'Brave starts showing "Managed by your organization".')
    BraveLite         = @(1, 'Rewards, Carteira, VPN e Leo deixam de funcionar no Brave.', 'Rewards, Wallet, VPN and Leo stop working in Brave.')
    FirefoxTelemetry  = @(1, 'O Firefox passa a mostrar que é gerenciado pela organização.', 'Firefox starts showing that it is managed by your organization.')
    OfficeTelemetry   = @(1)
    DevTelemetry      = @(1)
    NvidiaTelemetry   = @(1)
    ErrorReporting    = @(1, 'Quando um app trava, o Windows não procura solução nem avisa a Microsoft.', 'When an app crashes, Windows does not look for a fix or report it to Microsoft.')
    SearchIndexOff    = @(2, 'A pesquisa de arquivos no Iniciar e no Explorador fica bem mais lenta, e o Outlook pode não achar e-mails.', 'File search in Start and File Explorer gets much slower, and Outlook may not find emails.')
    StartClean        = @(1)
    StartNoRecommended = @(1, 'Usa uma opção feita para escolas. Uma atualização grande do Windows pode desfazer.', 'Uses an option made for schools. A major Windows update may undo it.')
    TaskbarClean      = @(1)
    EndTask           = @(1, 'Finalizar tarefa fecha o app na hora: o que não foi salvo nele se perde.', 'End task closes the app right away: anything unsaved in it is lost.')
    TaskbarLeft       = @(1)
    ExplorerThisPC    = @(1)
    QuickAccessClean  = @(1)
    FileExt           = @(1)
    HiddenFiles       = @(1, 'Arquivos do sistema que ficavam escondidos aparecem. Cuidado para não apagar.', 'System files that were hidden show up. Be careful not to delete them.')
    ClassicMenu       = @(1)
    NotificationsOff  = @(2, 'Você deixa de ver avisos de todos os apps (Discord, WhatsApp, e-mail) e do Windows.', 'You stop seeing alerts from every app (Discord, WhatsApp, email) and from Windows.')
    WindowsUx         = @(1)
    VisualFx          = @(2, 'O Windows fica sem animações, sombras e transparência: visual mais simples.', 'Windows loses animations, shadows and transparency: a plainer look.')
    WuDrivers         = @(2, 'Drivers novos (vídeo, Wi-Fi, áudio) não chegam mais pelo Windows Update: instale pelo site do fabricante.', 'New drivers (graphics, Wi-Fi, audio) no longer come through Windows Update: get them from the maker''s site.')
    DeliveryOpt       = @(1)
    WuManual          = @(2, 'Atualizações de segurança só entram quando você mandar. Abra o Windows Update de vez em quando.', 'Security updates only install when you say so. Open Windows Update every now and then.')
    NicPower          = @(1, 'A internet cai por alguns segundos ao aplicar.', 'The connection drops for a few seconds when applied.')
    WifiPower         = @(1, 'Em notebook na tomada, gasta um pouco mais de energia.', 'On a plugged-in laptop, it uses a bit more power.')
    DnsBest           = @(1, 'Troca o DNS da placa de rede. Redes de empresa ou escola podem precisar do DNS automático.', 'Changes the network adapter DNS. Work or school networks may need automatic DNS.')
    MouseAccel        = @(1, 'O ponteiro pode parecer diferente no começo: ajuste a sensibilidade se precisar.', 'The pointer may feel different at first: adjust the sensitivity if needed.')
    StickyKeys        = @(1, 'Quem usa esses recursos de acessibilidade precisa religar em Configurações.', 'People who use these accessibility features need to turn them back on in Settings.')
    UsbHidPower       = @(1, 'Em notebook, gasta um pouco mais de bateria.', 'On laptops, it uses a bit more battery.')
    Transparency      = @(1)
}
function Get-Risk([string]$Id) { $r = $SXRisk[$Id]; if ($r) { return [int]$r[0] } return 1 }
function Get-RiskWhy([string]$Id) { $r = $SXRisk[$Id]; if ($r -and @($r).Count -ge 3) { return (T $r[1] $r[2]) } return '' }

function Get-BadgesXaml($Badges) {
    $x = ''
    foreach ($b in @($Badges)) {
        $c = $BadgeColors[$b]
        if ($c) { $x += '<Border Style="{StaticResource Badge}" Background="' + $c[0] + '"><TextBlock Text="' + (X $c[2] $c[3]) + '" Foreground="' + $c[1] + '" FontSize="9.5" FontWeight="SemiBold"/></Border>' }
    }
    return $x
}
function Get-TipXaml($Info) {
    $s = Get-Tx $Info
    if ($s) { return ' ToolTip="' + (ConvertTo-XamlText $s) + '"' }
    return ''
}

$SecHeaders = @{}
function New-CardsXaml([string]$Tab) {
    $sb = New-Object System.Text.StringBuilder
    $section = $null
    foreach ($t in @($Catalog | Where-Object { $_.Tab -eq $Tab })) {
        if ($t.Sec -ne $section) {
            $section = $t.Sec
            $sid = 'sec_' + ($section -replace '\W', '_')
            $SecHeaders[$sid] = New-Object System.Collections.Generic.List[string]
            [void]$sb.AppendLine('<TextBlock x:Name="' + $sid + '" Style="{StaticResource SectionTitle}" Text="' + (ConvertTo-XamlText (Get-Tx $SXSections[$section])) + '"/>')
        }
        $SecHeaders[$sid].Add($t.Id)
        $opts = ''
        if ($t.Choices) {
            $i = 0
            $cur = Get-ItemChoice $t $Settings.Choices
            $chips = foreach ($c in $t.Choices) {
                '<RadioButton x:Name="opt_{0}_{1}" GroupName="opt_{0}" Style="{{StaticResource Chip}}" Content="{2}" IsChecked="{3}"/>' -f $t.Id, $i, (ConvertTo-XamlText (Get-Tx $c.Label)), $(if ([string]$c.Value -eq [string]$cur) { 'True' } else { 'False' })
                $i++
            }
            $opts = '<WrapPanel Margin="0,10,0,0">' + ($chips -join '') + '</WrapPanel>'
        }
        $badges = @($t.Badges)
        $lvl = if ($t.Live -and $ModeLive.Contains($t.Id)) { [int]$ModeLive[$t.Id] } elseif ($t.Live) { -1 } else { [int]$t.Level }
        if ($lvl -lt 0) { $lvText = T 'Na hora' 'Instant'; $lvColor = '#7D838C'; $lvTip = T 'Muda na hora, sem botão Aplicar. Não entra nos modos.' 'Changes instantly, no Apply button. Not part of the modes.' }
        else {
            $li = $LevelInfo[$lvl]; $lvText = [char]0x25CF + ' ' + (T $li[0] $li[1]); $lvColor = $li[2]
            $lvTip = switch ($lvl) {
                1 { T 'Entra nos modos Seguro, Balanceado e Completo.' 'Included in the Safe, Balanced and Full modes.' }
                2 { T 'Entra nos modos Balanceado e Completo.' 'Included in the Balanced and Full modes.' }
                3 { T 'Entra só no modo Completo.' 'Only included in the Full mode.' }
                default { T 'Opcional: não entra em nenhum modo, só se você marcar.' 'Optional: not part of any mode, only if you select it.' }
            }
            if ($t.Live) { $lvText += ' · ' + (T 'na hora' 'instant'); $lvTip += ' ' + (T 'Muda na hora, sem botão Aplicar.' 'Changes instantly, no Apply button.') }
        }
        $risk = Get-Risk $t.Id
        $ri = $RiskInfo[$risk]
        $riskTag = '<Border Style="{StaticResource Badge}" Background="' + $ri[2] + '" ToolTip="' + (X $ri[4] $ri[5]) + '"><TextBlock Text="' + (X $ri[0] $ri[1]) + '" Foreground="' + $ri[3] + '" FontSize="9.5" FontWeight="SemiBold"/></Border>'
        $why = Get-RiskWhy $t.Id
        $riskLine = ''
        if ($why) {
            $icon = if ($risk -ge 2) { '&#xE7BA;' } else { '&#xE946;' }
            $whyColor = if ($risk -ge 2) { $ri[3] } else { '#8B9099' }
            $riskLine = '<Grid Margin="0,8,0,0"><Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions><TextBlock Text="' + $icon + '" FontFamily="{StaticResource Icons}" FontSize="11" Foreground="' + $ri[3] + '" Margin="0,2,8,0"/><TextBlock Grid.Column="1" Text="' + (ConvertTo-XamlText $why) + '" Foreground="' + $whyColor + '" FontSize="11.5" TextWrapping="Wrap" LineHeight="16"/></Grid>'
        }
        $details = ''
        $info = Get-Tx $t.Info
        if ($info) {
            $details = '<Button x:Name="dt_' + $t.Id + '" Style="{StaticResource LinkBtn}" Content="' + (X 'Detalhes técnicos ▾' 'Technical details ▾') + '"/>' +
                       '<Border x:Name="dtb_' + $t.Id + '" Visibility="Collapsed" BorderBrush="#2A2D32" BorderThickness="2,0,0,0" Padding="10,1,0,1" Margin="0,6,0,0"><TextBlock Text="' + (ConvertTo-XamlText $info) + '" Foreground="#8B9099" FontSize="11.5" TextWrapping="Wrap" LineHeight="17"/></Border>'
        }
        $x = @"
<Border x:Name="card_$($t.Id)" Tag="$($t.Id)" Style="{StaticResource Card}">
  <Grid>
    <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
    <StackPanel Margin="0,0,16,0">
      <WrapPanel>
        <TextBlock Style="{StaticResource CardTitle}" Text="$(ConvertTo-XamlText (Get-Tx $t.Title))"/>$riskTag$(Get-BadgesXaml $badges)
        <Border x:Name="st_$($t.Id)" Style="{StaticResource Badge}" Visibility="Collapsed"><TextBlock x:Name="stx_$($t.Id)" FontSize="9.5" FontWeight="SemiBold"/></Border>
      </WrapPanel>
      <TextBlock Style="{StaticResource CardDesc}" Text="$(ConvertTo-XamlText (Get-Tx $t.Desc))"/>$riskLine$opts$details
    </StackPanel>
    <TextBlock Grid.Column="1" Text="$(ConvertTo-XamlText $lvText)" Foreground="$lvColor" FontSize="11" VerticalAlignment="Center" Margin="0,0,14,0" ToolTip="$(ConvertTo-XamlText $lvTip)"/>
    <CheckBox x:Name="tw_$($t.Id)" Grid.Column="2" Style="{StaticResource Toggle}" VerticalAlignment="Center"/>
  </Grid>
</Border>
"@
        [void]$sb.AppendLine($x)
    }
    return $sb.ToString()
}

function New-ActionXaml([string]$Id, $Title, $Desc, $Btn, [string]$Extra = '', [string]$BtnStyle = 'GhostBtn', $Info = $null) {
    @"
<Border Style="{StaticResource CardStatic}"$(Get-TipXaml $Info)>
  <Grid>
    <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
    <StackPanel Margin="0,0,18,0">
      <TextBlock Style="{StaticResource CardTitle}" Text="$(ConvertTo-XamlText (Get-Tx $Title))"/>
      <TextBlock Style="{StaticResource CardDesc}" Text="$(ConvertTo-XamlText (Get-Tx $Desc))"/>$Extra
    </StackPanel>
    <Button x:Name="act_$Id" Grid.Column="1" Content="$(ConvertTo-XamlText (Get-Tx $Btn))" Style="{StaticResource $BtnStyle}" MinWidth="110" VerticalAlignment="Center"/>
  </Grid>
</Border>
"@
}

function New-AppsXaml {
    $sb = New-Object System.Text.StringBuilder
    $apps = @(Get-SXApps)
    foreach ($cat in $SXAppCats.Keys) {
        [void]$sb.AppendLine('<TextBlock Style="{StaticResource SectionTitle}" Text="' + (ConvertTo-XamlText (Get-Tx $SXAppCats[$cat])) + '"/>')
        foreach ($a in ($apps | Where-Object { $_.Cat -eq $cat })) {
            $btn = if ($a.Url) { X 'Abrir site' 'Open site' } else { X 'Instalar' 'Install' }
            $tip = if ($a.Pkgs) { ' ToolTip="winget: ' + (ConvertTo-XamlText ((@($a.Pkgs) | ForEach-Object { $_.Id }) -join ', ')) + '"' } else { '' }
            [void]$sb.AppendLine(@"
<Border x:Name="appc_$($a.Id)" Style="{StaticResource CardStatic}"$tip>
  <Grid>
    <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
    <StackPanel Margin="0,0,18,0">
      <WrapPanel>
        <TextBlock Style="{StaticResource CardTitle}" Text="$(ConvertTo-XamlText $a.Name)"/>
        <Border x:Name="ast_$($a.Id)" Style="{StaticResource Badge}" Visibility="Collapsed"><TextBlock x:Name="astx_$($a.Id)" FontSize="9.5" FontWeight="SemiBold"/></Border>
      </WrapPanel>
      <TextBlock Style="{StaticResource CardDesc}" Text="$(ConvertTo-XamlText (Get-Tx $a.Desc))"/>
    </StackPanel>
    <Button x:Name="inst_$($a.Id)" Grid.Column="1" Content="$btn" Style="{StaticResource GhostBtn}" MinWidth="110" VerticalAlignment="Center"/>
  </Grid>
</Border>
"@)
        }
    }
    return $sb.ToString()
}

function New-CleanXaml([string]$Grp) {
    $sb = New-Object System.Text.StringBuilder
    foreach ($c in (Get-SXCleanCats | Where-Object { $_.Grp -eq $Grp })) {
        $badge = if (-not $c.All) { Get-BadgesXaml @('MANUAL') } else { '' }
        [void]$sb.AppendLine(@"
<Border x:Name="clc_$($c.Id)" Tag="$($c.Id)" Style="{StaticResource Card}">
  <Grid>
    <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
    <StackPanel Margin="0,0,16,0">
      <WrapPanel><TextBlock Style="{StaticResource CardTitle}" Text="$(ConvertTo-XamlText (Get-Tx $c.Title))"/>$badge</WrapPanel>
      <TextBlock Style="{StaticResource CardDesc}" Text="$(ConvertTo-XamlText (Get-Tx $c.Desc))"/>
    </StackPanel>
    <TextBlock x:Name="csz_$($c.Id)" Grid.Column="1" Text="-" Foreground="#9AA0A8" FontSize="12" MinWidth="120" TextAlignment="Right" VerticalAlignment="Center" Margin="0,0,16,0"/>
    <CheckBox x:Name="cl_$($c.Id)" Grid.Column="2" Style="{StaticResource Toggle}" VerticalAlignment="Center"/>
  </Grid>
</Border>
"@)
    }
    return $sb.ToString()
}

function New-SXXaml {
    $nav = New-Object System.Text.StringBuilder
    $panels = New-Object System.Text.StringBuilder
    $first = $true
    foreach ($d in $TabDefs) {
        if ($d.Grp) { [void]$nav.AppendLine('<TextBlock Style="{StaticResource NavGroup}" Text="' + (X $d.Grp[0] $d.Grp[1]).ToUpper() + '"/>') }
        [void]$nav.AppendLine(('<RadioButton x:Name="nav_{0}" Style="{{StaticResource NavButton}}"{1}><StackPanel Orientation="Horizontal"><TextBlock Text="{2}" Style="{{StaticResource NavIcon}}"/><TextBlock Text="{3}" VerticalAlignment="Center"/></StackPanel></RadioButton>' -f $d.Id, $(if ($first) { ' IsChecked="True"' } else { '' }), $d.Icon, (ConvertTo-XamlText (Get-Tx $d.Nav))))
        $head = ''
        $body = ''
        switch ($d.Id) {
            'Home' {
                $cards = foreach ($m in $ModeDefs) {
                    $color = $LevelInfo[$m.Lvl][2]
                    $bars = (1..3 | ForEach-Object { '<Border Width="22" Height="4" CornerRadius="2" Margin="0,0,4,0" Background="{0}"/>' -f $(if ($_ -le $m.Lvl) { $color } else { '#2A2D32' }) }) -join ''
                    ('<RadioButton x:Name="hm_{0}" GroupName="SXMode" Style="{{StaticResource ModeCard}}"><StackPanel>' +
                     '<StackPanel Orientation="Horizontal" Margin="0,2,0,0">{3}</StackPanel>' +
                     '<TextBlock Text="{1}" FontSize="19" FontWeight="SemiBold" Foreground="#F4F5F7" Margin="0,14,0,0"/>' +
                     '<TextBlock Text="{2}" FontSize="12" Foreground="#8B9099" TextWrapping="Wrap" Margin="0,6,0,0" LineHeight="17" MinHeight="51"/>' +
                     '<TextBlock x:Name="hmc_{0}" FontSize="12" FontWeight="SemiBold" Foreground="{4}" Margin="0,12,0,0"/>' +
                     '</StackPanel></RadioButton>') -f $m.Lvl, (ConvertTo-XamlText (Get-Tx $m.Name)), (ConvertTo-XamlText (Get-Tx $m.Desc)), $bars, $color
                }
                $body = @"
<UniformGrid Columns="3" Margin="0,18,0,0">$($cards -join '')</UniformGrid>
<Border Background="#16171B" BorderBrush="#1F2125" BorderThickness="1" CornerRadius="12" Padding="20,16,16,16" Margin="0,12,10,0">
  <StackPanel>
    <TextBlock x:Name="ModeSumTitle" FontSize="15" FontWeight="SemiBold" Foreground="#F4F5F7" Text="$(X 'Nenhum modo selecionado' 'No mode selected')"/>
    <TextBlock x:Name="ModeSumText" FontSize="12" Foreground="#8B9099" TextWrapping="Wrap" Margin="0,4,0,0" Text="$(X 'Escolha um modo acima ou marque os itens nas abas.' 'Pick a mode above or select items in the tabs.')"/>
  </StackPanel>
</Border>
<Border Style="{StaticResource CardStatic}" Margin="0,12,10,0" Padding="20,16,16,16">
  <Grid>
    <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
    <Grid Width="62" Height="62" VerticalAlignment="Center">
      <Ellipse Stroke="#24272C" StrokeThickness="6" Margin="3"/>
      <Path x:Name="ScoreArc" Stroke="{DynamicResource Accent}" StrokeThickness="6" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/>
      <TextBlock x:Name="ScoreText" Text="-" FontSize="14" FontWeight="SemiBold" Foreground="#F4F5F7" HorizontalAlignment="Center" VerticalAlignment="Center"/>
    </Grid>
    <StackPanel Grid.Column="1" Margin="18,0,16,0" VerticalAlignment="Center">
      <TextBlock x:Name="HomeStatus" Style="{StaticResource CardTitle}" FontSize="14.5" Text="$(X 'Lendo o estado do PC...' 'Reading the PC state...')"/>
      <TextBlock x:Name="HomeHealth" Style="{StaticResource CardDesc}" Text="$(X 'Saúde ainda não verificada.' 'Health not checked yet.')"/>
    </StackPanel>
    <Button x:Name="BtnHomeHealth" Grid.Column="2" Content="$(X 'Verificar saúde' 'Check health')" Style="{StaticResource GhostBtn}" VerticalAlignment="Center"/>
  </Grid>
</Border>
<Grid Margin="0,22,0,8">
  <TextBlock Text="$(X 'Meu PC' 'My PC')" FontSize="12" FontWeight="SemiBold" Foreground="#8B9099" VerticalAlignment="Center"/>
  <Button x:Name="BtnCopyHw" HorizontalAlignment="Right" Content="$(X 'Copiar' 'Copy')" Style="{StaticResource TextBtn}"/>
</Grid>
<Border Style="{StaticResource CardStatic}"><StackPanel x:Name="HwList"><TextBlock Text="$(X 'Lendo o hardware...' 'Reading hardware...')" Foreground="#7D838C"/></StackPanel></Border>
"@
            }
            { $_ -in 'Perf', 'Privacy', 'Interface', 'Net' } {
                $head = '<Button x:Name="all_{0}" Content="{1}" Style="{{StaticResource TextBtn}}"/><Button x:Name="none_{0}" Content="{2}" Style="{{StaticResource TextBtn}}" Margin="2,0,0,0"/>' -f $d.Id, (X 'Marcar recomendados' 'Select recommended'), (X 'Desmarcar' 'Clear')
                $body = New-CardsXaml $d.Id
                if ($d.Id -eq 'Net') {
                    $mono = '<TextBlock x:Name="{0}" FontFamily="Cascadia Mono, Consolas" FontSize="11.5" Foreground="#A3A9B1" Margin="0,10,0,0" TextWrapping="Wrap" Visibility="Collapsed"/>'
                    $body += '<TextBlock Style="{StaticResource SectionTitle}" Text="' + (X 'Testes (só leitura)' 'Tests (read-only)') + '"/>'
                    $body += New-ActionXaml 'NetTest' @('Teste de conexão', 'Connection test') @('Ping para o roteador, Cloudflare e Google (média, jitter e perda) e velocidade de download.', 'Ping to the router, Cloudflare and Google (average, jitter and loss) and download speed.') @('Testar', 'Test') ($mono -f 'NetResult')
                    $dnsBtns = '<WrapPanel Margin="0,10,0,0"><Button x:Name="BtnDnsApply" Content="' + (X 'Usar o mais rápido' 'Use the fastest') + '" Style="{StaticResource GhostBtn}" Margin="0,0,8,0"/><Button x:Name="BtnDnsReset" Content="' + (X 'Voltar ao automático' 'Back to automatic') + '" Style="{StaticResource TextBtn}"/></WrapPanel>'
                    $body += New-ActionXaml 'DnsTest' @('Teste de DNS', 'DNS test') @('Compara Cloudflare, Google, Quad9, OpenDNS e o seu DNS atual. O teste não troca nada.', 'Compares Cloudflare, Google, Quad9, OpenDNS and your current DNS. The test changes nothing.') @('Testar', 'Test') (($mono -f 'DnsResult') + $dnsBtns)
                }
            }
            'Apps' {
                $head = '<RadioButton x:Name="SegInstall" GroupName="AppsSeg" Style="{StaticResource Chip}" Content="' + (X 'Instalar' 'Install') + '" IsChecked="True"/><RadioButton x:Name="SegRemove" GroupName="AppsSeg" Style="{StaticResource Chip}" Content="' + (X 'Remover' 'Remove') + '"/>'
                $recCount = @(Get-SXRemovables | Where-Object { $_.Rec }).Count
                $body = @"
<StackPanel x:Name="AppsInstall">
  <Border Background="#1E1B14" BorderBrush="#3A3220" BorderThickness="1" CornerRadius="8" Padding="14,10" Margin="0,16,0,0">
    <TextBlock TextWrapping="Wrap" Foreground="#E3BC6E" FontSize="12" Text="$(X 'Instale um de cada vez. Tudo vem do winget (fontes oficiais), instala em silêncio e aparece no console. O que já está no PC mostra INSTALADO; se tiver versão nova, o botão vira Atualizar.' 'Install one at a time. Everything comes from winget (official sources), installs silently and shows in the console. What is already on the PC shows INSTALLED; if there is a newer version, the button turns into Update.')"/>
  </Border>
  $(New-AppsXaml)
</StackPanel>
<StackPanel x:Name="AppsRemove" Visibility="Collapsed">
  <TextBlock Style="{StaticResource SectionTitle}" Text="$(X 'Em um clique' 'One click')"/>
  $(New-ActionXaml 'RemoveRec' @('Remoção recomendada', 'Recommended removal') @("Remove até $recCount apps de fábrica que quase ninguém usa (Notícias, Clima, Clipchamp, Copilot...). Não mexe na Store, Xbox, Fotos, Calculadora, Bloco de Notas nem Edge.", "Removes up to $recCount preinstalled apps almost nobody uses (News, Weather, Clipchamp, Copilot...). Does not touch the Store, Xbox, Photos, Calculator, Notepad or Edge.") @('Remover', 'Remove') '' 'AccentBtn')
  $(New-ActionXaml 'RemoveOneDrive' @('OneDrive', 'OneDrive') @('Desinstala e impede que volte sozinho. Seus arquivos na pasta OneDrive ficam no PC.', 'Uninstalls it and keeps it from coming back. Your files in the OneDrive folder stay on the PC.') @('Remover', 'Remove'))
  <Grid Margin="2,22,0,8">
    <TextBlock Text="$(X 'Escolher o que remover' 'Choose what to remove')" FontSize="12" FontWeight="SemiBold" Foreground="#8B9099" VerticalAlignment="Center"/>
    <Button x:Name="BtnRemoveSel" HorizontalAlignment="Right" Content="$(X 'Remover selecionados' 'Remove selected')" Style="{StaticResource GhostBtn}"/>
  </Grid>
  <StackPanel x:Name="RemoveList"><TextBlock Text="$(X 'Lendo os apps instalados...' 'Reading installed apps...')" Foreground="#7D838C" Margin="2,0,0,0"/></StackPanel>
</StackPanel>
"@
            }
            'Theme' {
                $sw = foreach ($s in @(@(190, 'Ciano', 'Cyan'), @(215, 'Azul', 'Blue'), @(240, 'Índigo', 'Indigo'), @(265, 'Roxo', 'Purple'), @(295, 'Magenta', 'Magenta'), @(325, 'Rosa', 'Pink'), @(355, 'Vermelho', 'Red'), @(25, 'Laranja', 'Orange'), @(45, 'Âmbar', 'Amber'), @(95, 'Lima', 'Lime'), @(145, 'Verde', 'Green'), @(170, 'Turquesa', 'Teal'), @(-1, 'Grafite', 'Graphite'))) {
                    $hex = (Get-SXAccentHex ([int]$s[0])).Accent
                    '<Button x:Name="sw_{0}" Tag="{1}" Style="{{StaticResource Swatch}}" Background="{2}" ToolTip="{3}"/>' -f $(if ($s[0] -lt 0) { 'gray' } else { $s[0] }), $s[0], $hex, (X $s[1] $s[2])
                }
                $styles = foreach ($s in @(@('Rings', 'Anéis', 'Rings'), @('Waves', 'Ondas', 'Waves'), @('Hex', 'Hexágonos', 'Hexagons'), @('Aurora', 'Aurora', 'Aurora'), @('Minimal', 'Minimal', 'Minimal'))) {
                    '<RadioButton x:Name="ws_{0}" GroupName="WallStyle" Style="{{StaticResource Chip}}" Content="{1}" Margin="0,0,6,6"/>' -f $s[0], (X $s[1] $s[2])
                }
                $modeCard = {
                    param($Key, $Title, $Desc)
                    '<Border Style="{StaticResource CardStatic}"><Grid><Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>' +
                    '<StackPanel Margin="0,0,16,0"><TextBlock Style="{StaticResource CardTitle}" Text="' + (X $Title[0] $Title[1]) + '"/><TextBlock Style="{StaticResource CardDesc}" Text="' + (X $Desc[0] $Desc[1]) + '"/></StackPanel>' +
                    '<StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center">' +
                    '<RadioButton x:Name="' + $Key + '_0" GroupName="' + $Key + '" Style="{StaticResource Chip}" Content="' + (X 'Escuro' 'Dark') + '"/>' +
                    '<RadioButton x:Name="' + $Key + '_1" GroupName="' + $Key + '" Style="{StaticResource Chip}" Content="' + (X 'Claro' 'Light') + '" Margin="0"/>' +
                    '</StackPanel></Grid></Border>'
                }
                $togCard = {
                    param($Key, $Title, $Desc)
                    '<Border x:Name="tc_' + $Key + '" Tag="' + $Key + '" Style="{StaticResource Card}"><Grid><Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>' +
                    '<StackPanel Margin="0,0,16,0"><TextBlock Style="{StaticResource CardTitle}" Text="' + (X $Title[0] $Title[1]) + '"/><TextBlock Style="{StaticResource CardDesc}" Text="' + (X $Desc[0] $Desc[1]) + '"/></StackPanel>' +
                    '<CheckBox x:Name="' + $Key + '" Grid.Column="1" Style="{StaticResource Toggle}" VerticalAlignment="Center"/></Grid></Border>'
                }
                $winCards = (& $modeCard 'ThSys' @('Tema do Windows', 'Windows theme') @('Barra de tarefas, Iniciar, central de notificações e menus do sistema.', 'Taskbar, Start, notification center and system menus.')) +
                            (& $modeCard 'ThApp' @('Tema dos apps', 'App theme') @('Configurações, Explorador e os apps que seguem o tema do Windows.', 'Settings, File Explorer and apps that follow the Windows theme.')) +
                            (& $togCard 'AccentBar' @('Cor na barra de tarefas e no Iniciar', 'Color on the taskbar and Start') @('Usa a cor escolhida acima. Só aparece com o tema do Windows escuro.', 'Uses the color picked above. Only shows with the dark Windows theme.')) +
                            (& $togCard 'AccentTitle' @('Cor nas barras de título e bordas', 'Color on title bars and borders') @('Barra de título e borda das janelas com a cor escolhida.', 'Window title bars and borders in the picked color.'))
                $transp = (New-CardsXaml 'Theme') -replace '<TextBlock x:Name="sec_theme_win"[^>]*/>', ''
                $body = @"
<Grid Margin="0,18,0,0">
  <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
  <Border CornerRadius="10" BorderBrush="#26292E" BorderThickness="1" Width="448" Height="252" VerticalAlignment="Top" ClipToBounds="True">
    <Image x:Name="WallPreview" Stretch="UniformToFill"/>
  </Border>
  <StackPanel Grid.Column="1" Margin="24,0,0,0">
    <TextBlock Text="$(X 'Cor principal' 'Main color')" FontSize="12" FontWeight="SemiBold" Foreground="#8B9099"/>
    <Slider x:Name="HueSlider" Style="{StaticResource HueSlider}" Minimum="0" Maximum="359" SmallChange="1" LargeChange="10" IsMoveToPointEnabled="True" Margin="0,10,0,0"/>
    <WrapPanel Margin="0,12,0,0">$($sw -join '')</WrapPanel>
    <TextBlock Text="$(X 'Estilo do wallpaper' 'Wallpaper style')" FontSize="12" FontWeight="SemiBold" Foreground="#8B9099" Margin="0,16,0,8"/>
    <WrapPanel>$($styles -join '')</WrapPanel>
    <Button x:Name="BtnApplyWall" Content="$(X 'Aplicar wallpaper' 'Apply wallpaper')" Style="{StaticResource AccentBtn}" HorizontalAlignment="Left" Margin="0,12,0,0"/>
    <TextBlock Text="$(X 'Gerado no seu PC, na resolução do monitor. Fica em Imagens\SXTh3us.' 'Generated on your PC at your display resolution. Saved in Pictures\SXTh3us.')" Foreground="#6B717A" FontSize="11.5" TextWrapping="Wrap" Margin="0,8,0,0"/>
  </StackPanel>
</Grid>
<Grid Margin="2,24,0,8">
  <TextBlock Text="$(X 'Cores do Windows' 'Windows colors')" FontSize="12" FontWeight="SemiBold" Foreground="#8B9099" VerticalAlignment="Center"/>
  <Button x:Name="BtnAccentApply" HorizontalAlignment="Right" Content="$(X 'Aplicar a cor atual no Windows' 'Apply the current color to Windows')" Style="{StaticResource TextBtn}" Visibility="Collapsed"/>
</Grid>
$winCards
$transp
<TextBlock Text="$(X 'Desligar as duas opções de cor volta o Windows para o azul padrão. Tema e transparência mudam na hora; a cor reinicia a barra de tarefas por um instante.' 'Turning both color options off brings Windows back to the default blue. Theme and transparency change instantly; the color restarts the taskbar for a moment.')" Foreground="#6B717A" FontSize="11.5" TextWrapping="Wrap" Margin="2,6,0,0"/>
"@
            }
            'Clean' {
                $head = '<Button x:Name="BtnAnalyze" Content="' + (X 'Analisar' 'Analyze') + '" Style="{StaticResource GhostBtn}"/><Button x:Name="BtnCleanAll" Content="' + (X 'Limpar tudo' 'Clean all') + '" Style="{StaticResource AccentBtn}" Margin="8,0,0,0" ToolTip="' + (X 'Analisa e limpa só os itens seguros (sem o selo MANUAL).' 'Analyzes and cleans only the safe items (without the MANUAL tag).') + '"/>'
                $chips = foreach ($b in (Get-SXBrowsers)) { '<CheckBox x:Name="br_{0}" Style="{{StaticResource ChipCheck}}" Content="{1}"/>' -f $b.Id, $b.Name }
                $body = @"
<Grid Margin="0,14,0,0">
  <TextBlock x:Name="CleanStatus" Foreground="#9AA0A8" FontSize="12" Text="$(X 'Clique em Analisar para ver quanto cada item ocupa.' 'Click Analyze to see how much each item takes.')"/>
</Grid>
<ProgressBar x:Name="CleanProgress" Height="3" Margin="0,8,0,0" Minimum="0" Maximum="100" Value="0" Style="{StaticResource ThinProgress}"/>
<TextBlock Style="{StaticResource SectionTitle}" Text="Windows"/>
$(New-CleanXaml 'win')
<Grid Margin="2,22,0,8">
  <TextBlock Text="$(X 'Navegadores' 'Browsers')" FontSize="12" FontWeight="SemiBold" Foreground="#8B9099" VerticalAlignment="Center"/>
  <WrapPanel HorizontalAlignment="Right">$($chips -join '')</WrapPanel>
</Grid>
$(New-CleanXaml 'browser')
<Grid Margin="0,14,0,0">
  <TextBlock x:Name="CleanTotal" Foreground="#C9CED6" FontSize="12.5" VerticalAlignment="Center"/>
  <Button x:Name="BtnCleanSel" HorizontalAlignment="Right" Content="$(X 'Limpar selecionados' 'Clean selected')" Style="{StaticResource GhostBtn}"/>
</Grid>
"@
            }
            'Health' {
                $head = '<Button x:Name="BtnHealthFixAll" Content="' + (X 'Corrigir tudo' 'Fix all') + '" Style="{StaticResource GhostBtn}" IsEnabled="False"/><Button x:Name="BtnHealthScan" Content="' + (X 'Verificar' 'Check') + '" Style="{StaticResource AccentBtn}" Margin="8,0,0,0"/>'
                $body = @"
<TextBlock x:Name="HealthStatus" Foreground="#9AA0A8" FontSize="12" Margin="0,14,0,0" Text="$(X 'Clique em Verificar. Leva uns 20 segundos.' 'Click Check. It takes about 20 seconds.')"/>
<ProgressBar x:Name="HealthProgress" Height="3" Margin="0,8,0,10" Minimum="0" Maximum="100" Value="0" Style="{StaticResource ThinProgress}"/>
<StackPanel x:Name="HealthList"/>
"@
            }
            'Tools' {
                $ram = '<TextBlock x:Name="RamText" Foreground="#9AA0A8" FontSize="12" Margin="0,8,0,0"/>'
                $body = '<TextBlock Style="{StaticResource SectionTitle}" Text="' + (X 'Memória' 'Memory') + '"/>' +
                    (New-ActionXaml 'RamClean' @('Limpar memória RAM', 'Clear RAM') @('Esvazia a memória em espera e reduz a memória usada pelos processos.', 'Empties standby memory and trims memory used by processes.') @('Limpar agora', 'Clear now') $ram 'AccentBtn') +
                    '<TextBlock Style="{StaticResource SectionTitle}" Text="' + (X 'Sistema' 'System') + '"/>' +
                    (New-ActionXaml 'RestartExplorer' @('Reiniciar o Explorer', 'Restart Explorer') @('Recarrega a barra de tarefas, o Iniciar e as janelas de pastas.', 'Reloads the taskbar, Start and folder windows.') @('Reiniciar', 'Restart')) +
                    (New-ActionXaml 'OptimizeDrive' @('Otimizar a unidade do sistema', 'Optimize the system drive') @('TRIM no SSD ou desfragmentação no HD.', 'TRIM on SSDs or defrag on HDDs.') @('Otimizar', 'Optimize')) +
                    (New-ActionXaml 'WuScan' @('Procurar atualizações', 'Check for updates') @('Abre o Windows Update e procura atualizações.', 'Opens Windows Update and checks for updates.') @('Procurar', 'Check')) +
                    (New-ActionXaml 'Repair' @('Reparar o Windows', 'Repair Windows') @('DISM /RestoreHealth + sfc /scannow. Leva de 10 a 30 minutos.', 'DISM /RestoreHealth + sfc /scannow. Takes 10 to 30 minutes.') @('Reparar', 'Repair')) +
                    (New-ActionXaml 'RestorePointNow' @('Criar ponto de restauração', 'Create a restore point') @('Cria um ponto de restauração do sistema.', 'Creates a system restore point.') @('Criar', 'Create')) +
                    '<TextBlock Style="{StaticResource SectionTitle}" Text="' + (X 'Conta e atalho' 'Account and shortcut') + '"/>' +
                    (New-ActionXaml 'Account' @('Nome de usuário e senha', 'User name and password') @('Troca o nome da conta e o nome que aparece no Windows, e coloca ou remove a senha.', 'Changes the account name and the name shown in Windows, and sets or removes the password.') @('Abrir', 'Open')) +
                    (New-ActionXaml 'Shortcut' @('Atalho na área de trabalho', 'Desktop shortcut') @('Guarda uma cópia em C:\Program Files\SXTh3us e cria atalhos com ícone na área de trabalho e no Iniciar.', 'Keeps a copy in C:\Program Files\SXTh3us and creates shortcuts with an icon on the desktop and in Start.') @('Criar', 'Create')) +
                    '<TextBlock Style="{StaticResource SectionTitle}" Text="' + (X 'Segurança' 'Safety') + '"/>' +
                    (New-ActionXaml 'Revert' @('Desfazer ajustes', 'Undo changes') @('Volta registro, serviços, tarefas, boot, pagefile, energia, rede e DNS ao que eram antes do SXTh3us.', 'Restores registry, services, tasks, boot, pagefile, power, network and DNS to how they were before SXTh3us.') @('Desfazer', 'Undo')) +
                    (New-ActionXaml 'Logs' @('Pasta de logs', 'Logs folder') @('Tudo que o app fez fica registrado em %ProgramData%\SXTh3us\logs.', 'Everything the app did is recorded in %ProgramData%\SXTh3us\logs.') @('Abrir', 'Open') '' 'TextBtn')
            }
            'About' {
                $body = @"
<Border Style="{StaticResource CardStatic}" Margin="0,18,0,0" Padding="22,20">
  <StackPanel>
    <StackPanel Orientation="Horizontal">
      <TextBlock Text="SXTh3us" FontFamily="{StaticResource Display}" FontWeight="SemiBold" FontSize="22" Foreground="#F4F5F7"/>
      <TextBlock Text="Tweaks" FontFamily="{StaticResource Display}" FontSize="22" Foreground="#7D838C" Margin="7,0,0,0"/>
      <TextBlock Text="v$($SXConfig.Version)" FontSize="12" Foreground="{DynamicResource Accent}" Margin="10,0,0,3" VerticalAlignment="Bottom"/>
    </StackPanel>
    <TextBlock TextWrapping="Wrap" Foreground="#A3A9B1" Margin="0,10,0,0" LineHeight="19" Text="$(X 'Kit de pós-formatação para Windows 11: deixa o sistema limpo, sem telemetria e ajustado para jogos, edição e streaming. Tudo é explicado, tudo pode ser desfeito e nada é baixado de sites estranhos.' 'Post-install kit for Windows 11: leaves the system clean, without telemetry and tuned for games, editing and streaming. Everything is explained, everything can be undone and nothing comes from shady sites.')"/>
    <WrapPanel Margin="0,16,0,0">
      <Button x:Name="BtnGitHub" Content="GitHub" Style="{StaticResource AccentBtn}" Margin="0,0,8,0"/>
      <Button x:Name="BtnDataDir" Content="$(X 'Abrir pasta de dados' 'Open data folder')" Style="{StaticResource GhostBtn}"/>
    </WrapPanel>
  </StackPanel>
</Border>
<TextBlock Style="{StaticResource SectionTitle}" Text="$(X 'Como funciona' 'How it works')"/>
<Border Style="{StaticResource CardStatic}">
  <TextBlock TextWrapping="Wrap" Foreground="#A3A9B1" LineHeight="20" Text="$((X '1. Escolha um modo (Seguro, Balanceado ou Completo) ou marque itens nas abas.~~2. Clique em Aplicar selecionados. Antes, o app cria um ponto de restauração e guarda o valor antigo de cada ajuste.~~3. Itens que já estão ativos são pulados. Itens que não se aplicam ao seu PC ficam desligados.~~4. Mudou de ideia? Ferramentas > Desfazer ajustes.' '1. Pick a mode (Safe, Balanced or Full) or select items in the tabs.~~2. Click Apply selected. First the app creates a restore point and saves the old value of each setting.~~3. Items that are already active are skipped. Items that do not apply to your PC stay off.~~4. Changed your mind? Tools > Undo changes.').Replace('~~', '&#10;'))"/>
</Border>
<TextBlock Style="{StaticResource SectionTitle}" Text="$(X 'Onde ficam os arquivos' 'Where files are kept')"/>
<Border Style="{StaticResource CardStatic}">
  <TextBlock TextWrapping="Wrap" Foreground="#A3A9B1" LineHeight="20" FontFamily="Cascadia Mono, Consolas" FontSize="12" Text="%ProgramData%\SXTh3us\logs&#10;%ProgramData%\SXTh3us\undo&#10;%APPDATA%\SXTh3us\settings.json&#10;$(X 'Imagens' 'Pictures')\SXTh3us"/>
</Border>
<TextBlock Style="{StaticResource SectionTitle}" Text="$(X 'Licença' 'License')"/>
<Border Style="{StaticResource CardStatic}">
  <TextBlock TextWrapping="Wrap" Foreground="#7D838C" LineHeight="19" Text="$(X 'Licença MIT. Projeto independente, sem afiliação com Microsoft, NVIDIA, AMD, Valve, Epic ou qualquer outra marca citada; os nomes pertencem aos donos. Os programas são baixados das fontes oficiais pelo winget e seguem as licenças de cada um.' 'MIT License. Independent project, not affiliated with Microsoft, NVIDIA, AMD, Valve, Epic or any other brand mentioned; names belong to their owners. Programs are downloaded from official sources through winget and follow their own licenses.')"/>
</Border>
"@
            }
        }
        $title = if ($d.Id -eq 'Home') { T 'Início' 'Home' } else { Get-Tx $d.Nav }
        [void]$panels.AppendLine(@"
<ScrollViewer x:Name="panel_$($d.Id)" Style="{StaticResource PanelScroll}" Visibility="$(if ($first) { 'Visible' } else { 'Collapsed' })">
  <StackPanel Margin="30,22,20,24">
    <Grid Margin="0,0,0,2">
      <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
      <StackPanel>
        <TextBlock Text="$(ConvertTo-XamlText $title)" Style="{StaticResource H1}"/>
        <TextBlock Text="$(ConvertTo-XamlText (Get-Tx $d.Sub))" Style="{StaticResource H2}"/>
      </StackPanel>
      <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Top" Margin="16,4,0,0">$head</StackPanel>
    </Grid>
    $body
  </StackPanel>
</ScrollViewer>
"@)
        $first = $false
    }
    return @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="SXTh3us Tweaks" Width="1180" Height="820" MinWidth="980" MinHeight="600"
        WindowStyle="SingleBorderWindow" ResizeMode="CanResize" WindowStartupLocation="CenterScreen"
        Background="#0C0D0F" Foreground="#E8EAED" FontFamily="Segoe UI Variable Text, Segoe UI" FontSize="13"
        UseLayoutRounding="True" TextOptions.TextFormattingMode="Display">
  <WindowChrome.WindowChrome>
    <WindowChrome CaptionHeight="44" ResizeBorderThickness="6" GlassFrameThickness="0" CornerRadius="0" UseAeroCaptionButtons="False"/>
  </WindowChrome.WindowChrome>
  <Window.Resources>
    <SolidColorBrush x:Key="Accent" Color="#5BB8C9"/>
    <SolidColorBrush x:Key="AccentHover" Color="#70C6D5"/>
    <SolidColorBrush x:Key="AccentSoft" Color="#14262A"/>
    <SolidColorBrush x:Key="AccentText" Color="#071214"/>
    <FontFamily x:Key="Icons">Segoe Fluent Icons, Segoe MDL2 Assets</FontFamily>
    <FontFamily x:Key="Display">Segoe UI Variable Display, Segoe UI</FontFamily>

    <Style TargetType="ToolTip">
      <Setter Property="Foreground" Value="#C9CED6"/>
      <Setter Property="Background" Value="#1B1D21"/>
      <Setter Property="BorderBrush" Value="#2C2F35"/>
      <Setter Property="MaxWidth" Value="460"/>
      <Setter Property="HasDropShadow" Value="False"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ToolTip">
            <Border Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="1" CornerRadius="8" Padding="12,9">
              <TextBlock Text="{Binding Content, RelativeSource={RelativeSource TemplatedParent}}" TextWrapping="Wrap" FontSize="12" LineHeight="18"/>
            </Border>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style TargetType="ScrollBar">
      <Setter Property="Width" Value="6"/>
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ScrollBar">
            <Track x:Name="PART_Track" IsDirectionReversed="True">
              <Track.Thumb><Thumb><Thumb.Template><ControlTemplate TargetType="Thumb"><Border CornerRadius="3" Background="#2A2D32"/></ControlTemplate></Thumb.Template></Thumb></Track.Thumb>
            </Track>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="PanelScroll" TargetType="ScrollViewer">
      <Setter Property="VerticalScrollBarVisibility" Value="Auto"/>
      <Setter Property="HorizontalScrollBarVisibility" Value="Disabled"/>
      <Setter Property="Margin" Value="0,4,8,0"/>
    </Style>
    <Style x:Key="H1" TargetType="TextBlock">
      <Setter Property="FontFamily" Value="{StaticResource Display}"/>
      <Setter Property="FontSize" Value="24"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Foreground" Value="#F4F5F7"/>
    </Style>
    <Style x:Key="H2" TargetType="TextBlock">
      <Setter Property="FontSize" Value="12.5"/>
      <Setter Property="Foreground" Value="#7D838C"/>
      <Setter Property="Margin" Value="0,5,0,0"/>
      <Setter Property="TextWrapping" Value="Wrap"/>
    </Style>
    <Style x:Key="SectionTitle" TargetType="TextBlock">
      <Setter Property="FontSize" Value="12"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Foreground" Value="#8B9099"/>
      <Setter Property="Margin" Value="2,22,0,8"/>
    </Style>
    <Style x:Key="CardTitle" TargetType="TextBlock">
      <Setter Property="FontSize" Value="13.5"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Foreground" Value="#E8EAED"/>
      <Setter Property="VerticalAlignment" Value="Center"/>
    </Style>
    <Style x:Key="CardDesc" TargetType="TextBlock">
      <Setter Property="FontSize" Value="12"/>
      <Setter Property="Foreground" Value="#7D838C"/>
      <Setter Property="TextWrapping" Value="Wrap"/>
      <Setter Property="LineHeight" Value="17"/>
      <Setter Property="Margin" Value="0,3,0,0"/>
    </Style>
    <Style x:Key="Badge" TargetType="Border">
      <Setter Property="CornerRadius" Value="4"/>
      <Setter Property="Padding" Value="6,1,6,1"/>
      <Setter Property="Margin" Value="8,1,0,0"/>
      <Setter Property="VerticalAlignment" Value="Center"/>
    </Style>
    <Style x:Key="Card" TargetType="Border">
      <Setter Property="Background" Value="#16171B"/>
      <Setter Property="BorderBrush" Value="#1F2125"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="CornerRadius" Value="10"/>
      <Setter Property="Padding" Value="18,14,16,14"/>
      <Setter Property="Margin" Value="0,0,0,6"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="ToolTipService.InitialShowDelay" Value="450"/>
      <Setter Property="ToolTipService.ShowDuration" Value="30000"/>
      <Style.Triggers>
        <Trigger Property="IsMouseOver" Value="True">
          <Setter Property="Background" Value="#1A1B1F"/>
          <Setter Property="BorderBrush" Value="#2A2D32"/>
        </Trigger>
      </Style.Triggers>
    </Style>
    <Style x:Key="CardStatic" TargetType="Border" BasedOn="{StaticResource Card}">
      <Setter Property="Cursor" Value="Arrow"/>
    </Style>
    <Style x:Key="Toggle" TargetType="CheckBox">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Focusable" Value="False"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="CheckBox">
            <Grid Width="40" Height="20" Background="Transparent">
              <Border x:Name="Track" CornerRadius="10" Background="Transparent" BorderBrush="#5C6169" BorderThickness="1"/>
              <Border x:Name="TrackOn" CornerRadius="10" Background="{DynamicResource Accent}" Opacity="0"/>
              <Ellipse x:Name="Knob" Width="12" Height="12" Fill="#A3A9B1" HorizontalAlignment="Left" Margin="4,0,0,0">
                <Ellipse.RenderTransform><TranslateTransform X="0"/></Ellipse.RenderTransform>
              </Ellipse>
            </Grid>
            <ControlTemplate.Triggers>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="Knob" Property="Fill" Value="#0C0D0F"/>
                <Trigger.EnterActions>
                  <BeginStoryboard><Storyboard>
                    <DoubleAnimation Storyboard.TargetName="Knob" Storyboard.TargetProperty="(UIElement.RenderTransform).(TranslateTransform.X)" To="20" Duration="0:0:0.14"><DoubleAnimation.EasingFunction><CubicEase EasingMode="EaseOut"/></DoubleAnimation.EasingFunction></DoubleAnimation>
                    <DoubleAnimation Storyboard.TargetName="TrackOn" Storyboard.TargetProperty="Opacity" To="1" Duration="0:0:0.14"/>
                  </Storyboard></BeginStoryboard>
                </Trigger.EnterActions>
                <Trigger.ExitActions>
                  <BeginStoryboard><Storyboard>
                    <DoubleAnimation Storyboard.TargetName="Knob" Storyboard.TargetProperty="(UIElement.RenderTransform).(TranslateTransform.X)" To="0" Duration="0:0:0.14"><DoubleAnimation.EasingFunction><CubicEase EasingMode="EaseOut"/></DoubleAnimation.EasingFunction></DoubleAnimation>
                    <DoubleAnimation Storyboard.TargetName="TrackOn" Storyboard.TargetProperty="Opacity" To="0" Duration="0:0:0.14"/>
                  </Storyboard></BeginStoryboard>
                </Trigger.ExitActions>
              </Trigger>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Track" Property="BorderBrush" Value="#80868F"/></Trigger>
              <Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.35"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="Chip" TargetType="RadioButton">
      <Setter Property="Foreground" Value="#9AA0A8"/>
      <Setter Property="FontSize" Value="12"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Margin" Value="0,0,6,0"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="RadioButton">
            <Border x:Name="Bg" CornerRadius="6" Padding="10,3,10,4" BorderThickness="1" BorderBrush="#2A2D32" Background="Transparent"><ContentPresenter/></Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Bg" Property="BorderBrush" Value="#3A3F46"/></Trigger>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="Bg" Property="BorderBrush" Value="{DynamicResource Accent}"/>
                <Setter TargetName="Bg" Property="Background" Value="{DynamicResource AccentSoft}"/>
                <Setter Property="Foreground" Value="#E8EAED"/>
              </Trigger>
              <Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.4"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="ChipCheck" TargetType="CheckBox">
      <Setter Property="Foreground" Value="#9AA0A8"/>
      <Setter Property="FontSize" Value="12"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Margin" Value="6,0,0,0"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="CheckBox">
            <Border x:Name="Bg" CornerRadius="6" Padding="10,3,10,4" BorderThickness="1" BorderBrush="#2A2D32" Background="Transparent"><ContentPresenter/></Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Bg" Property="BorderBrush" Value="#3A3F46"/></Trigger>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="Bg" Property="BorderBrush" Value="{DynamicResource Accent}"/>
                <Setter TargetName="Bg" Property="Background" Value="{DynamicResource AccentSoft}"/>
                <Setter Property="Foreground" Value="#E8EAED"/>
              </Trigger>
              <Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.35"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="NavButton" TargetType="RadioButton">
      <Setter Property="Foreground" Value="#8B9099"/>
      <Setter Property="FontSize" Value="13.5"/>
      <Setter Property="Height" Value="36"/>
      <Setter Property="Margin" Value="10,1,10,1"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="GroupName" Value="Nav"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="RadioButton">
            <Border x:Name="Bg" CornerRadius="6" Background="Transparent">
              <Grid>
                <Border x:Name="Bar" Width="3" Height="16" CornerRadius="1.5" HorizontalAlignment="Left" Background="{DynamicResource Accent}" Opacity="0"/>
                <ContentPresenter VerticalAlignment="Center" Margin="14,0,0,0"/>
              </Grid>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Bg" Property="Background" Value="#141518"/><Setter Property="Foreground" Value="#E8EAED"/></Trigger>
              <Trigger Property="IsChecked" Value="True"><Setter TargetName="Bg" Property="Background" Value="#17181C"/><Setter TargetName="Bar" Property="Opacity" Value="1"/><Setter Property="Foreground" Value="#F4F5F7"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="NavIcon" TargetType="TextBlock">
      <Setter Property="FontFamily" Value="{StaticResource Icons}"/>
      <Setter Property="FontSize" Value="14"/>
      <Setter Property="Margin" Value="0,0,12,0"/>
      <Setter Property="VerticalAlignment" Value="Center"/>
    </Style>
    <Style x:Key="ChromeBtn" TargetType="Button">
      <Setter Property="Width" Value="46"/>
      <Setter Property="Height" Value="36"/>
      <Setter Property="Foreground" Value="#8B9099"/>
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="FontFamily" Value="{StaticResource Icons}"/>
      <Setter Property="FontSize" Value="10"/>
      <Setter Property="WindowChrome.IsHitTestVisibleInChrome" Value="True"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button"><Border Background="{TemplateBinding Background}"><ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/></Border></ControlTemplate>
        </Setter.Value>
      </Setter>
      <Style.Triggers>
        <Trigger Property="IsMouseOver" Value="True"><Setter Property="Background" Value="#1B1D21"/><Setter Property="Foreground" Value="#F4F5F7"/></Trigger>
      </Style.Triggers>
    </Style>
    <Style x:Key="CloseBtn" TargetType="Button" BasedOn="{StaticResource ChromeBtn}">
      <Style.Triggers>
        <Trigger Property="IsMouseOver" Value="True"><Setter Property="Background" Value="#C42B1C"/><Setter Property="Foreground" Value="#FFFFFF"/></Trigger>
      </Style.Triggers>
    </Style>
    <Style x:Key="GhostBtn" TargetType="Button">
      <Setter Property="Foreground" Value="#C9CED6"/>
      <Setter Property="FontSize" Value="12.5"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="BorderBrush" Value="#2C2F35"/>
      <Setter Property="Padding" Value="14,7,14,7"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="1" CornerRadius="6" Padding="{TemplateBinding Padding}"><ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
      <Style.Triggers>
        <Trigger Property="IsMouseOver" Value="True"><Setter Property="BorderBrush" Value="#3A3F46"/><Setter Property="Background" Value="#1A1C1F"/><Setter Property="Foreground" Value="#F4F5F7"/></Trigger>
        <Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.4"/></Trigger>
      </Style.Triggers>
    </Style>
    <Style x:Key="TextBtn" TargetType="Button">
      <Setter Property="Foreground" Value="#8B9099"/>
      <Setter Property="FontSize" Value="12"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="Padding" Value="10,5,10,5"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border Background="{TemplateBinding Background}" CornerRadius="6" Padding="{TemplateBinding Padding}"><ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
      <Style.Triggers>
        <Trigger Property="IsMouseOver" Value="True"><Setter Property="Background" Value="#1A1C1F"/><Setter Property="Foreground" Value="#E8EAED"/></Trigger>
        <Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.4"/></Trigger>
      </Style.Triggers>
    </Style>
    <Style x:Key="LinkBtn" TargetType="Button">
      <Setter Property="Foreground" Value="#6B717A"/>
      <Setter Property="FontSize" Value="11.5"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Focusable" Value="False"/>
      <Setter Property="HorizontalAlignment" Value="Left"/>
      <Setter Property="Margin" Value="0,8,0,0"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button"><Border Background="Transparent"><ContentPresenter/></Border></ControlTemplate>
        </Setter.Value>
      </Setter>
      <Style.Triggers>
        <Trigger Property="IsMouseOver" Value="True"><Setter Property="Foreground" Value="{DynamicResource Accent}"/></Trigger>
      </Style.Triggers>
    </Style>
    <Style x:Key="SearchField" TargetType="TextBox">
      <Setter Property="Foreground" Value="#E8EAED"/>
      <Setter Property="CaretBrush" Value="#E8EAED"/>
      <Setter Property="SelectionBrush" Value="{DynamicResource Accent}"/>
      <Setter Property="FontSize" Value="12.5"/>
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="BorderThickness" Value="0"/>
      <Setter Property="Padding" Value="30,8,10,8"/>
      <Setter Property="VerticalContentAlignment" Value="Center"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="TextBox"><Border Background="{TemplateBinding Background}"><ScrollViewer x:Name="PART_ContentHost" VerticalAlignment="Center"/></Border></ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="ResultBtn" TargetType="Button">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Focusable" Value="False"/>
      <Setter Property="HorizontalContentAlignment" Value="Stretch"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="Bd" Background="#16171B" BorderBrush="#1F2125" BorderThickness="1" CornerRadius="10" Padding="16,12" Margin="0,0,0,6"><ContentPresenter/></Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Bd" Property="BorderBrush" Value="{DynamicResource Accent}"/><Setter TargetName="Bd" Property="Background" Value="#1A1B1F"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="NavGroup" TargetType="TextBlock">
      <Setter Property="FontSize" Value="10.5"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Foreground" Value="#575C64"/>
      <Setter Property="Margin" Value="24,14,0,5"/>
    </Style>
    <Style x:Key="PrimaryBtn" TargetType="Button">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Foreground" Value="#0C0D0F"/>
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="Body" CornerRadius="6" Padding="18,8,18,8" Background="#E8EAED"><ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Body" Property="Background" Value="#FFFFFF"/></Trigger>
              <Trigger Property="IsPressed" Value="True"><Setter TargetName="Body" Property="Opacity" Value="0.85"/></Trigger>
              <Trigger Property="IsEnabled" Value="False"><Setter TargetName="Body" Property="Opacity" Value="0.35"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="AccentBtn" TargetType="Button">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Foreground" Value="{DynamicResource AccentText}"/>
      <Setter Property="FontSize" Value="12.5"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Padding" Value="16,7,16,7"/>
      <Setter Property="HorizontalContentAlignment" Value="Center"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="Body" CornerRadius="6" Padding="{TemplateBinding Padding}" Background="{DynamicResource Accent}"><ContentPresenter HorizontalAlignment="{TemplateBinding HorizontalContentAlignment}" VerticalAlignment="Center"/></Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Body" Property="Background" Value="{DynamicResource AccentHover}"/></Trigger>
              <Trigger Property="IsPressed" Value="True"><Setter TargetName="Body" Property="Opacity" Value="0.85"/></Trigger>
              <Trigger Property="IsEnabled" Value="False"><Setter TargetName="Body" Property="Opacity" Value="0.35"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="ModeCard" TargetType="RadioButton">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Focusable" Value="False"/>
      <Setter Property="HorizontalContentAlignment" Value="Stretch"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="RadioButton">
            <Border x:Name="Bd" Background="#16171B" BorderBrush="#1F2125" BorderThickness="2" CornerRadius="12" Padding="18,16,18,16" Margin="0,0,10,0">
              <Grid>
                <ContentPresenter/>
                <Border x:Name="Tick" Visibility="Collapsed" HorizontalAlignment="Right" VerticalAlignment="Top" Width="24" Height="24" CornerRadius="12" Background="{DynamicResource Accent}" Margin="0,-4,-6,0">
                  <TextBlock Text="&#xE73E;" FontFamily="{StaticResource Icons}" FontSize="12" Foreground="{DynamicResource AccentText}" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                </Border>
              </Grid>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Bd" Property="BorderBrush" Value="#34373D"/><Setter TargetName="Bd" Property="Background" Value="#1A1B1F"/></Trigger>
              <Trigger Property="IsChecked" Value="True"><Setter TargetName="Bd" Property="BorderBrush" Value="{DynamicResource Accent}"/><Setter TargetName="Bd" Property="Background" Value="{DynamicResource AccentSoft}"/><Setter TargetName="Tick" Property="Visibility" Value="Visible"/></Trigger>
              <Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.45"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="Swatch" TargetType="Button">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Width" Value="28"/>
      <Setter Property="Height" Value="28"/>
      <Setter Property="Margin" Value="0,0,8,8"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Grid>
              <Ellipse x:Name="Ring" Stroke="#3A3F46" StrokeThickness="1.5"/>
              <Ellipse Fill="{TemplateBinding Background}" Margin="4"/>
            </Grid>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Ring" Property="Stroke" Value="#E8EAED"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="HueSlider" TargetType="Slider">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Slider">
            <Grid Height="22">
              <Border Height="10" CornerRadius="5" VerticalAlignment="Center" Margin="9,0,9,0">
                <Border.Background>
                  <LinearGradientBrush StartPoint="0,0" EndPoint="1,0">
                    <GradientStop Color="#C95B5B" Offset="0"/>
                    <GradientStop Color="#C9C95B" Offset="0.1667"/>
                    <GradientStop Color="#5BC95B" Offset="0.3333"/>
                    <GradientStop Color="#5BC9C9" Offset="0.5"/>
                    <GradientStop Color="#5B5BC9" Offset="0.6667"/>
                    <GradientStop Color="#C95BC9" Offset="0.8333"/>
                    <GradientStop Color="#C95B5B" Offset="1"/>
                  </LinearGradientBrush>
                </Border.Background>
              </Border>
              <Track x:Name="PART_Track">
                <Track.DecreaseRepeatButton><RepeatButton Command="{x:Static Slider.DecreaseLarge}" Opacity="0" Focusable="False"/></Track.DecreaseRepeatButton>
                <Track.IncreaseRepeatButton><RepeatButton Command="{x:Static Slider.IncreaseLarge}" Opacity="0" Focusable="False"/></Track.IncreaseRepeatButton>
                <Track.Thumb>
                  <Thumb Width="18" Height="18"><Thumb.Template><ControlTemplate TargetType="Thumb"><Ellipse Fill="#F4F5F7" Stroke="#0C0D0F" StrokeThickness="2"/></ControlTemplate></Thumb.Template></Thumb>
                </Track.Thumb>
              </Track>
            </Grid>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="Field" TargetType="TextBox">
      <Setter Property="Foreground" Value="#E8EAED"/>
      <Setter Property="CaretBrush" Value="#E8EAED"/>
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="Padding" Value="8,6,8,6"/>
      <Setter Property="Margin" Value="0,6,0,0"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="TextBox">
            <Border x:Name="Bd" Background="#0F1012" BorderBrush="#2C2F35" BorderThickness="1" CornerRadius="6"><ScrollViewer x:Name="PART_ContentHost" Margin="{TemplateBinding Padding}"/></Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="Bd" Property="BorderBrush" Value="{DynamicResource Accent}"/></Trigger>
              <Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.45"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="PwField" TargetType="PasswordBox">
      <Setter Property="Foreground" Value="#E8EAED"/>
      <Setter Property="CaretBrush" Value="#E8EAED"/>
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="Padding" Value="8,6,8,6"/>
      <Setter Property="Margin" Value="0,6,0,0"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="PasswordBox">
            <Border x:Name="Bd" Background="#0F1012" BorderBrush="#2C2F35" BorderThickness="1" CornerRadius="6"><ScrollViewer x:Name="PART_ContentHost" Margin="{TemplateBinding Padding}"/></Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="Bd" Property="BorderBrush" Value="{DynamicResource Accent}"/></Trigger>
              <Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.45"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="FieldLabel" TargetType="TextBlock">
      <Setter Property="FontSize" Value="12"/>
      <Setter Property="Foreground" Value="#8B9099"/>
      <Setter Property="Margin" Value="0,14,0,0"/>
    </Style>
    <Style x:Key="ThinProgress" TargetType="ProgressBar">
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ProgressBar">
            <Grid>
              <Border x:Name="PART_Track" CornerRadius="1.5" Background="#1C1E22"/>
              <Border x:Name="PART_Indicator" CornerRadius="1.5" HorizontalAlignment="Left" Background="{DynamicResource Accent}"/>
            </Grid>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
  </Window.Resources>

  <Grid>
  <Border x:Name="Shell">
    <Grid>
      <Grid.RowDefinitions><RowDefinition Height="44"/><RowDefinition Height="*"/></Grid.RowDefinitions>
      <Grid Grid.Row="0">
        <StackPanel Orientation="Horizontal" VerticalAlignment="Center" Margin="22,0,0,0">
          <TextBlock Text="SXTh3us" FontFamily="{StaticResource Display}" FontWeight="SemiBold" FontSize="14" Foreground="#F4F5F7"/>
          <TextBlock Text="Tweaks" FontFamily="{StaticResource Display}" FontSize="14" Margin="5,0,0,0" Foreground="#7D838C"/>
          <TextBlock x:Name="VersionText" FontSize="11" Margin="10,1,0,0" Foreground="#4F545C" VerticalAlignment="Center"/>
        </StackPanel>
        <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Top">
          <Button x:Name="BtnMin" Style="{StaticResource ChromeBtn}" Content="&#xE921;"/>
          <Button x:Name="BtnMax" Style="{StaticResource ChromeBtn}" Content="&#xE922;"/>
          <Button x:Name="BtnClose" Style="{StaticResource CloseBtn}" Content="&#xE8BB;"/>
        </StackPanel>
      </Grid>
      <Grid Grid.Row="1">
        <Grid.ColumnDefinitions><ColumnDefinition Width="224"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
        <DockPanel Grid.Column="0">
          <StackPanel DockPanel.Dock="Bottom" Margin="12,0,12,16">
            <Grid Margin="6,0,0,0">
              <TextBlock Text="$(X 'Idioma' 'Language')" Foreground="#8B9099" FontSize="12" VerticalAlignment="Center"/>
              <StackPanel Orientation="Horizontal" HorizontalAlignment="Right">
                <RadioButton x:Name="LangPt" GroupName="Lang" Style="{StaticResource Chip}" Content="PT"/>
                <RadioButton x:Name="LangEn" GroupName="Lang" Style="{StaticResource Chip}" Content="EN" Margin="0"/>
              </StackPanel>
            </Grid>
          </StackPanel>
          <Border DockPanel.Dock="Top" Margin="12,6,12,6" Background="#141518" BorderBrush="#212328" BorderThickness="1" CornerRadius="8">
            <Grid>
              <TextBlock Text="&#xE721;" FontFamily="{StaticResource Icons}" FontSize="12" Foreground="#6B717A" VerticalAlignment="Center" Margin="11,0,0,0" IsHitTestVisible="False"/>
              <TextBlock x:Name="SearchHint" Text="$(X 'Buscar ajuste ou app' 'Search settings or apps')" FontSize="12.5" Foreground="#5C6169" VerticalAlignment="Center" Margin="31,0,0,0" IsHitTestVisible="False"/>
              <TextBox x:Name="SearchBox" Style="{StaticResource SearchField}"/>
            </Grid>
          </Border>
          <ScrollViewer VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled"><StackPanel Margin="0,0,0,8">$($nav.ToString())</StackPanel></ScrollViewer>
        </DockPanel>
        <Border Grid.Column="1" Background="#111215" BorderBrush="#1C1E22" BorderThickness="1,1,0,0" CornerRadius="10,0,0,0">
          <Grid>
            <Grid.RowDefinitions><RowDefinition Height="*"/><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
            <Grid x:Name="ContentHost" Grid.Row="0">$($panels.ToString())
              <ScrollViewer x:Name="panel_Search" Style="{StaticResource PanelScroll}" Visibility="Collapsed">
                <StackPanel Margin="30,22,20,24">
                  <TextBlock x:Name="SearchTitle" Style="{StaticResource H1}"/>
                  <TextBlock x:Name="SearchSub" Style="{StaticResource H2}" Margin="0,5,0,16"/>
                  <StackPanel x:Name="SearchList"/>
                </StackPanel>
              </ScrollViewer>
            </Grid>
            <Border Grid.Row="1" BorderBrush="#1C1E22" BorderThickness="0,1,0,0" Padding="28,12,16,12">
              <Grid>
                <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                <StackPanel VerticalAlignment="Center" Margin="0,0,24,0">
                  <Grid>
                    <TextBlock x:Name="StatusText" Foreground="#9AA0A8" FontSize="12" TextTrimming="CharacterEllipsis" Margin="0,0,44,0"/>
                    <TextBlock x:Name="PctText" HorizontalAlignment="Right" Foreground="{DynamicResource Accent}" FontSize="12" FontWeight="SemiBold"/>
                  </Grid>
                  <ProgressBar x:Name="Progress" Height="3" Margin="0,7,0,0" Minimum="0" Maximum="100" Value="0" Style="{StaticResource ThinProgress}"/>
                </StackPanel>
                <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center">
                  <CheckBox x:Name="RestorePointToggle" Style="{StaticResource Toggle}" IsChecked="True" VerticalAlignment="Center"/>
                  <TextBlock Text="$(X 'Ponto de restauração' 'Restore point')" Foreground="#8B9099" FontSize="12" Margin="8,0,0,0" VerticalAlignment="Center"/>
                  <Button x:Name="BtnConsole" Content="Console" Style="{StaticResource TextBtn}" Margin="16,0,0,0"/>
                  <Button x:Name="BtnClearSel" Content="$(X 'Limpar seleção' 'Clear selection')" Style="{StaticResource GhostBtn}" Margin="6,0,8,0"/>
                  <Button x:Name="BtnApply" Style="{StaticResource PrimaryBtn}"/>
                </StackPanel>
              </Grid>
            </Border>
            <Border x:Name="ConsoleHost" Grid.Row="2" Height="190" Visibility="Collapsed" Background="#0B0C0E" BorderBrush="#1C1E22" BorderThickness="0,1,0,0">
              <DockPanel>
                <Grid DockPanel.Dock="Top" Margin="28,8,14,0">
                  <TextBlock Text="Console" FontSize="12" FontWeight="SemiBold" Foreground="#9AA0A8" VerticalAlignment="Center"/>
                  <StackPanel Orientation="Horizontal" HorizontalAlignment="Right">
                    <Button x:Name="BtnOpenLogs" Content="$(X 'Abrir logs' 'Open logs')" Style="{StaticResource TextBtn}"/>
                    <Button x:Name="BtnClearLog" Content="$(X 'Limpar' 'Clear')" Style="{StaticResource TextBtn}" Margin="2,0,0,0"/>
                  </StackPanel>
                </Grid>
                <RichTextBox x:Name="LogBox" IsReadOnly="True" Background="Transparent" BorderThickness="0" Foreground="#A3A9B1"
                             FontFamily="Cascadia Mono, Consolas" FontSize="12" Padding="22,2,14,10"
                             VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled" IsUndoEnabled="False">
                  <FlowDocument PagePadding="0" FontFamily="Cascadia Mono, Consolas" FontSize="12" LineHeight="18"><Paragraph x:Name="LogPara" Margin="0"/></FlowDocument>
                </RichTextBox>
              </DockPanel>
            </Border>
          </Grid>
        </Border>
      </Grid>
    </Grid>
  </Border>

  <Grid x:Name="AcctOverlay" Visibility="Collapsed" Background="#C0000000">
    <Border Width="480" Background="#121316" BorderBrush="#2A2D32" BorderThickness="1" CornerRadius="12" Padding="26,22,26,22" HorizontalAlignment="Center" VerticalAlignment="Center">
      <StackPanel>
        <TextBlock Text="$(X 'Sua conta' 'Your account')" Style="{StaticResource H1}" FontSize="20"/>
        <TextBlock Style="{StaticResource H2}" Text="$(X 'Troque o nome que aparece no Windows e, se quiser, coloque uma senha. Dá para mudar depois em Ferramentas.' 'Change the name shown in Windows and, if you want, set a password. You can change it later in Tools.')"/>
        <TextBlock Style="{StaticResource FieldLabel}" Text="$(X 'Nome de usuário (login, sem espaços é melhor)' 'User name (login, better without spaces)')"/>
        <TextBox x:Name="AcctName" Style="{StaticResource Field}" MaxLength="20"/>
        <TextBlock Style="{StaticResource FieldLabel}" Text="$(X 'Nome de exibição' 'Display name')"/>
        <TextBox x:Name="AcctFull" Style="{StaticResource Field}" MaxLength="64"/>
        <TextBlock Style="{StaticResource FieldLabel}" Text="$(X 'Senha (deixe vazio para não usar)' 'Password (leave empty for none)')"/>
        <PasswordBox x:Name="AcctPw1" Style="{StaticResource PwField}"/>
        <TextBlock Style="{StaticResource FieldLabel}" Text="$(X 'Confirmar senha' 'Confirm password')"/>
        <PasswordBox x:Name="AcctPw2" Style="{StaticResource PwField}"/>
        <TextBlock x:Name="AcctNote" Foreground="#E3BC6E" FontSize="12" TextWrapping="Wrap" Margin="0,12,0,0" Visibility="Collapsed"/>
        <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,20,0,0">
          <Button x:Name="AcctSkip" Content="$(X 'Pular' 'Skip')" Style="{StaticResource TextBtn}" Margin="0,0,8,0"/>
          <Button x:Name="AcctSave" Content="$(X 'Salvar' 'Save')" Style="{StaticResource PrimaryBtn}"/>
        </StackPanel>
      </StackPanel>
    </Border>
  </Grid>

  <Grid x:Name="Overlay" Visibility="Collapsed" Background="#B3000000">
    <Border Width="480" Background="#121316" BorderBrush="#2A2D32" BorderThickness="1" CornerRadius="12" Padding="26,22,26,22" HorizontalAlignment="Center" VerticalAlignment="Center">
      <StackPanel>
        <TextBlock x:Name="DlgTitle" Style="{StaticResource H1}" FontSize="19" TextWrapping="Wrap"/>
        <TextBlock x:Name="DlgText" TextWrapping="Wrap" Foreground="#A3A9B1" Margin="0,10,0,0" LineHeight="19"/>
        <StackPanel x:Name="DlgButtons" Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,22,0,0"/>
      </StackPanel>
    </Border>
  </Grid>
  </Grid>
</Window>
"@
}

# =============================== INTERFACE (logica) ===============================
# Os handlers de evento rodam no escopo deste bloco: estado que muda fica em hashtables ($State, $Settings).
function Read-SXSettings {
    $s = @{ Lang = $(if ([Globalization.CultureInfo]::CurrentUICulture.Name -like 'pt*') { 'pt' } else { 'en' }); Hue = 190; WallStyle = 'Rings'; AccentBar = $false; AccentTitle = $false; Choices = @{} }
    try {
        if (Test-Path -LiteralPath $SXConfig.SettingsFile) {
            $j = Get-Content -LiteralPath $SXConfig.SettingsFile -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($j.Lang -in 'pt', 'en') { $s.Lang = [string]$j.Lang }
            if ($null -ne $j.Hue) { $h = [int]$j.Hue; if ($h -ge -1 -and $h -le 359) { $s.Hue = $h } }
            if ($j.WallStyle -in 'Rings', 'Waves', 'Hex', 'Aurora', 'Minimal') { $s.WallStyle = [string]$j.WallStyle }
            if ($null -ne $j.ThemeAccent) { $s.AccentBar = [bool]$j.ThemeAccent; $s.AccentTitle = [bool]$j.ThemeAccent }   # versao antiga: um toggle so
            if ($null -ne $j.AccentBar) { $s.AccentBar = [bool]$j.AccentBar }
            if ($null -ne $j.AccentTitle) { $s.AccentTitle = [bool]$j.AccentTitle }
            if ($j.Choices) { foreach ($p in $j.Choices.PSObject.Properties) { $s.Choices[$p.Name] = $p.Value } }
        }
    } catch { }
    return $s
}
function Save-SXSettings {
    try {
        $dir = Split-Path -Path $SXConfig.SettingsFile -Parent
        if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
        $o = [ordered]@{ Lang = $Settings.Lang; Hue = [int]$Settings.Hue; WallStyle = $Settings.WallStyle; AccentBar = [bool]$Settings.AccentBar; AccentTitle = [bool]$Settings.AccentTitle; Choices = $Settings.Choices }
        [IO.File]::WriteAllText($SXConfig.SettingsFile, (ConvertTo-Json -InputObject $o -Depth 4), (New-Object System.Text.UTF8Encoding $false))
    } catch { }
}

$BrushCache = @{}
function Get-Brush([string]$Hex) {
    if (-not $BrushCache.ContainsKey($Hex)) {
        # ::new e nao New-Object: o New-Object embrulha em PSObject e o ResourceDictionary (tipo object) nao desembrulha
        $b = [System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.Color][System.Windows.Media.ColorConverter]::ConvertFromString($Hex))
        $b.Freeze()
        $BrushCache[$Hex] = $b
    }
    return $BrushCache[$Hex]
}
function New-Th([double]$L, [double]$T, [double]$R, [double]$B) { New-Object System.Windows.Thickness $L, $T, $R, $B }
function Open-Folder([string]$Path) {
    try { if (-not (Test-Path -LiteralPath $Path)) { New-Item -ItemType Directory -Force -Path $Path | Out-Null }; Start-Process -FilePath "$env:WINDIR\explorer.exe" -ArgumentList ('"{0}"' -f $Path) } catch { }
}

# ------------------------------- console -------------------------------
$LogColors = @{ OK = '#7FD1A6'; WARN = '#E3BC6E'; ERRO = '#E06C6C'; NOTE = '#8FB3E8'; STEP = '#F4F5F7'; INFO = '#A3A9B1' }
function Add-LogLine([string]$Line) {
    if (-not $ui -or -not $ui.LogPara) { return }
    $p = $Line -split '\|', 2
    if ($p.Count -lt 2) { $lvl = 'INFO'; $msg = $Line } else { $lvl = $p[0]; $msg = $p[1] }
    $para = $ui.LogPara
    if ($para.Inlines.Count -gt 0) { $para.Inlines.Add((New-Object System.Windows.Documents.LineBreak)) }
    $time = New-Object System.Windows.Documents.Run ((Get-Date -Format 'HH:mm:ss') + '  ')
    $time.Foreground = Get-Brush '#4F545C'
    $para.Inlines.Add($time)
    $tag = switch ($lvl) { 'OK' { 'OK    ' } 'WARN' { (T 'AVISO ' 'WARN  ') } 'ERRO' { (T 'ERRO  ' 'ERROR ') } 'NOTE' { (T 'NOTA  ' 'NOTE  ') } 'STEP' { '>> ' } default { '      ' } }
    $color = if ($LogColors.ContainsKey($lvl)) { $LogColors[$lvl] } else { $LogColors.INFO }
    $run = New-Object System.Windows.Documents.Run ($tag + $msg)
    $run.Foreground = Get-Brush $color
    if ($lvl -eq 'STEP') { $run.FontWeight = 'SemiBold' }
    $para.Inlines.Add($run)
}
function Show-Console([bool]$Show) {
    $ui.ConsoleHost.Visibility = $(if ($Show) { 'Visible' } else { 'Collapsed' })
    if ($Show) { $ui.LogBox.ScrollToEnd() }
}

# ------------------------------- dialogos -------------------------------
function Show-Dialog([string]$Title, [string]$Text, $Buttons) {
    $ui.DlgTitle.Text = $Title
    $ui.DlgText.Text = $Text
    $ui.DlgButtons.Children.Clear()
    foreach ($b in @($Buttons)) {
        $btn = New-Object System.Windows.Controls.Button
        $btn.Content = $b.Text
        $btn.Style = $Window.FindResource($(if ($b.Style) { $b.Style } else { 'GhostBtn' }))
        $btn.Margin = New-Th 8 0 0 0
        $btn.Tag = $b.Action
        $btn.Add_Click({ $ui.Overlay.Visibility = 'Collapsed'; $a = $this.Tag; if ($a -is [scriptblock]) { & $a } })
        [void]$ui.DlgButtons.Children.Add($btn)
    }
    $ui.Overlay.Visibility = 'Visible'
}
function Show-Info([string]$Title, [string]$Text) { Show-Dialog $Title $Text @(@{ Text = 'OK'; Style = 'PrimaryBtn' }) }
function Show-Confirm([string]$Title, [string]$Text, [string]$Ok, [scriptblock]$Action) {
    Show-Dialog $Title $Text @(@{ Text = (T 'Cancelar' 'Cancel'); Style = 'TextBtn' }, @{ Text = $Ok; Style = 'PrimaryBtn'; Action = $Action })
}

# ------------------------------- jobs (worker em outro thread) -------------------------------
$Jobs = New-Object System.Collections.Generic.List[object]
$LogDir = Join-Path $SXConfig.DataDir 'logs'
$UndoDir = Join-Path $SXConfig.DataDir 'undo'

function Get-UiChoices {
    $h = @{}
    foreach ($t in $Catalog) {
        if (-not $t.Choices) { continue }
        $v = $null
        $n = @($t.Choices).Count
        for ($i = 0; $i -lt $n; $i++) { $r = $ui["opt_$($t.Id)_$i"]; if ($r -and $r.IsChecked) { $v = $t.Choices[$i].Value; break } }
        if ($null -eq $v) { $v = Get-ItemChoice $t @{} }
        $h[$t.Id] = $v
    }
    return $h
}
function New-SXCfg([hashtable]$Extra) {
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss-fff'
    $c = @{
        Lang = $SXLang; SharedText = $SharedScript.ToString(); NativeSrc = $NativeSrc; Choices = (Get-UiChoices); Title = $SXTitle
        LogFile = (Join-Path $LogDir "sxth3us-$stamp.log"); UndoDir = $UndoDir; JournalFile = (Join-Path $UndoDir "$stamp.json")
        WallpaperDir = $SXConfig.WallpaperDir; Hue = [int]$Settings.Hue; WallStyle = $Settings.WallStyle; AccentBar = [bool]$Settings.AccentBar; AccentTitle = [bool]$Settings.AccentTitle
        CleanIds = @(); Browsers = @(); RemoveNames = @()
    }
    if ($Extra) { foreach ($k in $Extra.Keys) { $c[$k] = $Extra[$k] } }
    return $c
}
function Start-SXJob([string]$Mode, $Ids, [hashtable]$Extra, $OnDone, $OnTick, $Ctx) {
    $idList = [string[]]@(@($Ids) | Where-Object { $_ })
    $res = [hashtable]::Synchronized(@{ Progress = 0; Status = ''; Done = $false; Reboot = $false })
    $rs = [runspacefactory]::CreateRunspace()
    $rs.ApartmentState = 'STA'
    $rs.ThreadOptions = 'ReuseThread'
    $rs.Open()
    $ps = [powershell]::Create()
    $ps.Runspace = $rs
    [void]$ps.AddScript($WorkerScript.ToString()).AddArgument($Mode).AddArgument($idList).AddArgument($Sync).AddArgument((New-SXCfg $Extra)).AddArgument($res)
    $job = @{ Mode = $Mode; PS = $ps; RS = $rs; Res = $res; OnDone = $OnDone; OnTick = $OnTick; Ctx = $Ctx; Handle = $null }
    $job.Handle = $ps.BeginInvoke()
    $Jobs.Add($job)
    return $job
}
function Test-Job([string]$Mode) { foreach ($j in $Jobs) { if ($j.Mode -eq $Mode) { return $true } }; return $false }
function Test-Busy { return (Test-Job 'run') }
function Stop-SXJobs {
    foreach ($j in @($Jobs)) { if ($j.Mode -ne 'run') { try { [void]$j.PS.BeginStop($null, $null) } catch { } } }
    $Jobs.Clear()
}
function Invoke-JobTick {
    $item = $null
    $n = 0
    while ($n -lt 400 -and $Sync.Queue.TryDequeue([ref]$item)) { Add-LogLine $item; $n++ }
    if ($n -gt 0) { $ui.LogBox.ScrollToEnd() }
    for ($i = $Jobs.Count - 1; $i -ge 0; $i--) {
        $j = $Jobs[$i]
        if ($j.Mode -eq 'run') {
            if ($j.Res.Status) { $ui.StatusText.Text = [string]$j.Res.Status }
            $ui.Progress.Value = [int]$j.Res.Progress
            $ui.PctText.Text = '{0}%' -f [int]$j.Res.Progress
        }
        if ($j.OnTick) { try { & $j.OnTick $j } catch { } }
        if (-not $j.Handle.IsCompleted) { continue }
        $Jobs.RemoveAt($i)
        try { [void]$j.PS.EndInvoke($j.Handle) } catch { Add-LogLine ('ERRO|' + $_.Exception.Message) }
        while ($Sync.Queue.TryDequeue([ref]$item)) { Add-LogLine $item }
        try { $j.PS.Dispose(); $j.RS.Dispose() } catch { }
        if ($j.OnDone) { try { & $j.OnDone $j } catch { Add-LogLine ('ERRO|' + $_.Exception.Message) } }
    }
}

function Set-BusyUi([bool]$Busy) {
    foreach ($k in @($ui.Keys)) {
        if ($k -like 'inst_*') { $ui[$k].IsEnabled = -not $Busy -and -not (Test-AppCurrent $k.Substring(5)) }
        elseif ($k -like 'hm_*') { $ui[$k].IsEnabled = -not $Busy }
        elseif ($k -like 'act_*' -and $k -notin 'act_Logs', 'act_NetTest', 'act_DnsTest', 'act_WuScan') { $ui[$k].IsEnabled = -not $Busy }
    }
    foreach ($k in 'LangPt', 'LangEn', 'BtnApplyWall', 'AccentBar', 'AccentTitle', 'BtnAccentApply', 'BtnCleanAll', 'BtnCleanSel', 'BtnRemoveSel', 'BtnDnsApply', 'BtnDnsReset') { if ($ui[$k]) { $ui[$k].IsEnabled = -not $Busy } }
    $ui.BtnAnalyze.IsEnabled = -not $Busy -and -not (Test-Job 'analyze')
    $ui.BtnHealthFixAll.IsEnabled = -not $Busy -and @($State.Fixable).Count -gt 0
    Update-Selection
}

# Kind: apply (sempre pergunta se quer reiniciar) | install | clean | remove | fix | action
function Start-Run([string[]]$Ids, [hashtable]$Extra, [string]$Kind = 'action', [scriptblock]$After = $null) {
    if (Test-Busy) { Show-Info (T 'Espere terminar' 'Wait for it to finish') (T 'Já tem uma tarefa rodando. Acompanhe no console; quando terminar, tente de novo.' 'A task is already running. Follow it in the console and try again when it finishes.'); return $null }
    Show-Console $true
    $ui.Progress.Value = 0
    $ui.PctText.Text = ''
    $ui.StatusText.Text = T 'Iniciando...' 'Starting...'
    $job = Start-SXJob 'run' $Ids $Extra { param($J) Complete-Run $J } $null @{ Kind = $Kind; Ids = @($Ids); After = $After }
    Set-BusyUi $true
    return $job
}
function Complete-Run($J) {
    Set-BusyUi $false
    $st = $J.Res.Stats
    if (-not $st) { $st = @{ OK = 0; WARN = 0; ERRO = 0 } }
    $ui.Progress.Value = 100
    $ui.PctText.Text = '100%'
    $summary = (T '{0} OK  |  {1} avisos  |  {2} erros' '{0} OK  |  {1} warnings  |  {2} errors') -f $st.OK, $st.WARN, $st.ERRO
    $ui.StatusText.Text = (T 'Concluído: {0}' 'Done: {0}') -f $summary
    $ids = @($J.Ctx.Ids)
    $kind = [string]$J.Ctx.Kind
    if (@($ids | Where-Object { $ById.ContainsKey($_) -or $_ -like 'Fix:*' -or $_ -eq 'Revert' }).Count) { Start-StatusProbe }
    if (@($ids | Where-Object { $_ -like 'Inst:*' }).Count) { $State.Installing = $null; Start-AppsProbe }
    if ($ids -contains 'RemoveAppx' -and $State.AppxLoaded) { Start-AppxProbe }
    if ($ids -contains 'Clean') { Show-Freed $J.Res.Freed }
    if ($ids -contains 'RamClean') { Update-Ram }
    $wu = [int]$J.Res.WuPending
    if ($wu -ne 0) { try { Start-Process 'ms-settings:windowsupdate-action' } catch { } }
    if ($kind -eq 'apply') {
        foreach ($id in $ids) { $cb = $ui["tw_$id"]; if ($cb -and -not $ById[$id].Live) { $cb.IsChecked = $false } }
        $State.Extras = @{}
        Clear-Mode
        Update-Selection
        $why = if ($J.Res.Reboot) { T 'Alguns ajustes só valem depois de reiniciar.' 'Some settings only take effect after a restart.' } else { T 'Reiniciar agora garante que tudo fique ativo.' 'Restarting now makes sure everything is active.' }
        if ($wu -gt 0) { $why = ((T '{0} atualizações do Windows encontradas: instale no Windows Update (já aberto) e depois reinicie.' '{0} Windows updates found: install them in Windows Update (already open), then restart.') -f $wu) }
        Show-RebootDialog (T 'Pronto!' 'Done!') ("$summary.`n`n$why")
    } elseif ($J.Res.Reboot) {
        Show-RebootDialog (T 'Reiniciar o PC?' 'Restart the PC?') (T 'Para terminar, o Windows precisa reiniciar.' 'To finish, Windows needs to restart.')
    }
    if ($J.Ctx.After) { & $J.Ctx.After }
}
function Show-RebootDialog([string]$Title, [string]$Text) {
    Show-Dialog $Title $Text @(
        @{ Text = (T 'Reiniciar depois' 'Restart later'); Style = 'GhostBtn' }
        @{ Text = (T 'Reiniciar agora' 'Restart now'); Style = 'PrimaryBtn'; Action = { Restart-SXNow } }
    )
}
function Restart-SXNow {
    Save-SXSettings
    try { Start-Process -FilePath "$env:WINDIR\System32\shutdown.exe" -ArgumentList '/r', '/t', '3' -WindowStyle Hidden; $State.ForceClose = $true; $Window.Close() }
    catch { Show-Info (T 'Não deu para reiniciar' 'Could not restart') $_.Exception.Message }
}

# ------------------------------- ajustes e selecao -------------------------------
function Set-ItemState([string]$Id, [string]$St) {
    $State.States[$Id] = $St
    $b = $ui["st_$Id"]; $tx = $ui["stx_$Id"]; $cb = $ui["tw_$Id"]
    if (-not $b) { return }
    switch ($St) {
        'on' { $b.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, 'AccentSoft'); $tx.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, 'Accent'); $tx.Text = [string][char]0x2713 + ' ' + (T 'ATIVO' 'ACTIVE'); $b.ToolTip = T 'Já está aplicado neste PC.' 'Already applied on this PC.'; $b.Visibility = 'Visible' }
        'na' { $b.Background = Get-Brush '#1D1F23'; $tx.Foreground = Get-Brush '#6B717A'; $tx.Text = 'N/A'; $b.ToolTip = T 'Não se aplica a este PC (falta o hardware ou o programa).' 'Does not apply to this PC (missing hardware or program).'; $b.Visibility = 'Visible' }
        default { $b.Visibility = 'Collapsed' }
    }
    if ($cb -and -not $ById[$Id].Live) {
        $cb.IsEnabled = ($St -ne 'na')
        if ($St -eq 'na') { $cb.IsChecked = $false }
    }
}
function Get-SelectedIds {
    @(foreach ($t in $Catalog) {
        if ($t.Live) { continue }
        $cb = $ui["tw_$($t.Id)"]
        if ($cb -and $cb.IsEnabled -and $cb.IsChecked) { $t.Id }
    })
}
function Get-ModeName([int]$Lvl) { Get-Tx ($ModeDefs | Where-Object { $_.Lvl -eq $Lvl }).Name }
function Get-LiveCount($Ex) { if ($Ex -and $Ex.ContainsKey('Live')) { return @($Ex.Live).Count } else { return 0 } }
function Get-ExtrasCount($Ex) {
    $n = 0
    foreach ($k in @($Ex.Keys)) { if ($k -ne 'Live') { $n++ } }
    return $n + (Get-LiveCount $Ex)
}
function Get-ExtrasText($Ex) {
    $p = @()
    if ($Ex.ContainsKey('Clean')) { $p += T 'limpeza' 'cleanup' }
    if ($Ex.ContainsKey('RemoveAppx')) { $p += T 'remoção de apps de fábrica' 'preinstalled app removal' }
    if ($Ex.ContainsKey('RemoveOneDrive')) { $p += T 'remoção do OneDrive' 'OneDrive removal' }
    if ($Ex.ContainsKey('WuScan')) { $p += T 'busca de atualizações' 'update check' }
    return $p
}
function Clear-Mode {
    $State.Mode = 0
    $State.ModeSet = ''
    foreach ($m in $ModeDefs) { $ui["hm_$($m.Lvl)"].IsChecked = $false }
}
function Update-Selection {
    $ids = @(Get-SelectedIds)
    $n = $ids.Count + (Get-ExtrasCount $State.Extras)
    $adj = $ids.Count + (Get-LiveCount $State.Extras)
    $can = ($n -gt 0) -and -not (Test-Busy)
    $mode = [int]$State.Mode
    $edited = $mode -and ((($ids | Sort-Object) -join ',') -ne $State.ModeSet)
    $name = if ($mode) { Get-ModeName $mode } else { '' }
    $ui.BtnApply.Content = if ($mode -and -not $edited) { (T 'Aplicar {0} ({1})' 'Apply {0} ({1})') -f $name, $n } else { (T 'Aplicar selecionados ({0})' 'Apply selected ({0})') -f $n }
    $ui.BtnApply.IsEnabled = $can
    $ui.BtnClearSel.IsEnabled = $can
    $ui.ModeSumTitle.Text = if ($mode -and $edited) { (T 'Modo {0} (editado)' 'Mode: {0} (edited)') -f $name } elseif ($mode) { (T 'Modo {0} selecionado' 'Mode: {0}') -f $name } elseif ($n -gt 0) { T 'Seleção personalizada' 'Custom selection' } else { T 'Nenhum modo selecionado' 'No mode selected' }
    $ui.ModeSumText.Text = if ($n -gt 0) { @(((T '{0} ajustes' '{0} settings') -f $adj)) + @(Get-ExtrasText $State.Extras) -join '  ·  ' } else { T 'Escolha um modo acima ou marque os itens nas abas.' 'Pick a mode above or select items in the tabs.' }
}
function Get-ModeIds([int]$Lvl) {
    @($Catalog | Where-Object { -not $_.Live -and $_.Level -ge 1 -and $_.Level -le $Lvl -and $State.States[$_.Id] -notin 'on', 'na' } | ForEach-Object { $_.Id })
}
function Get-ModeLive([int]$Lvl) {
    @(foreach ($k in $ModeLive.Keys) {
        if ($ModeLive[$k] -gt $Lvl) { continue }
        $on = $false
        try { $on = [bool](& $ById[$k].LiveGet) } catch { }
        if (-not $on) { $k }
    })
}
function Get-ModeExtras([int]$Lvl) {
    $ex = @{ Clean = $ModeClean[$Lvl] }
    if ($Lvl -ge 2) { $ex.RemoveAppx = @(Get-SXRemovables | Where-Object { $_.Rec } | ForEach-Object { $_.Name }) }
    if ($Lvl -ge 3) { $ex.RemoveOneDrive = $true; $ex.WuScan = $true }
    $live = @(Get-ModeLive $Lvl)
    if ($live.Count) { $ex.Live = $live }
    return $ex
}
function Update-ModeCounts {
    $loaded = $State.States.Count -gt 0
    foreach ($m in $ModeDefs) {
        $n = @(Get-ModeIds $m.Lvl).Count + @(Get-ModeLive $m.Lvl).Count
        $txt = if (-not $loaded) { T 'Lendo o estado do PC...' 'Reading the PC state...' } elseif ($n -eq 0) { T 'Ajustes já aplicados (só limpeza)' 'Settings already applied (cleanup only)' } else { (T '{0} ajustes a aplicar' '{0} settings to apply') -f $n }
        $ui["hmc_$($m.Lvl)"].Text = $txt
    }
    if ($loaded) {
        $valid = @($Catalog | Where-Object { -not $_.Live -and $_.Level -ge 1 -and $State.States[$_.Id] -ne 'na' })
        $on = @($valid | Where-Object { $State.States[$_.Id] -eq 'on' }).Count
        $ui.HomeStatus.Text = (T '{0} de {1} ajustes dos modos já ativos neste PC' '{0} of {1} mode settings already active on this PC') -f $on, $valid.Count
        Set-Score $(if ($valid.Count) { $on / $valid.Count } else { 0.0 })
    }
}
function Set-Score([double]$Pct) {
    $Pct = [Math]::Min(1.0, [Math]::Max(0.0, $Pct))
    $ui.ScoreText.Text = '{0}%' -f [int][Math]::Round($Pct * 100)
    $r = 25.0; $c = 31.0   # mesmo raio da linha central do anel de fundo (62 - margem 3 - meia espessura 3)
    if ($Pct -le 0.001) { $ui.ScoreArc.Data = $null; return }
    if ($Pct -ge 0.999) { $ui.ScoreArc.Data = [System.Windows.Media.EllipseGeometry]::new([System.Windows.Point]::new($c, $c), $r, $r); return }
    $a = 2 * [Math]::PI * $Pct
    $fig = [System.Windows.Media.PathFigure]::new()
    $fig.StartPoint = [System.Windows.Point]::new($c, $c - $r)
    $end = [System.Windows.Point]::new($c + $r * [Math]::Sin($a), $c - $r * [Math]::Cos($a))
    [void]$fig.Segments.Add([System.Windows.Media.ArcSegment]::new($end, [System.Windows.Size]::new($r, $r), 0.0, ($Pct -gt 0.5), [System.Windows.Media.SweepDirection]::Clockwise, $true))
    $g = [System.Windows.Media.PathGeometry]::new()
    [void]$g.Figures.Add($fig)
    $ui.ScoreArc.Data = $g
}
function Select-Mode([int]$Lvl) {
    $ids = @(Get-ModeIds $Lvl)
    foreach ($t in $Catalog) {
        if ($t.Live) { continue }
        $cb = $ui["tw_$($t.Id)"]
        if ($cb -and $cb.IsEnabled) { $cb.IsChecked = ($ids -contains $t.Id) }
    }
    $State.Extras = Get-ModeExtras $Lvl
    $State.Mode = $Lvl
    $State.ModeSet = (@(Get-SelectedIds) | Sort-Object) -join ','
    $ui["hm_$Lvl"].IsChecked = $true
    $ui.StatusText.Text = ''
    $ui.Progress.Value = 0
    $ui.PctText.Text = ''
    Update-Selection
}
function Invoke-Apply {
    $ids = @(Get-SelectedIds)
    $ex = $State.Extras
    if ($ids.Count -eq 0 -and $ex.Count -eq 0) { return }
    $parts = @(((T '{0} ajustes' '{0} settings') -f ($ids.Count + (Get-LiveCount $ex)))) + @(Get-ExtrasText $ex)
    $head = if ($State.Mode -and ((($ids | Sort-Object) -join ',') -eq $State.ModeSet)) { (T 'Modo {0}: ' 'Mode {0}: ') -f (Get-ModeName $State.Mode) } else { '' }
    $txt = $head + ($parts -join ', ') + '.'
    $high = @($ids | Where-Object { (Get-Risk $_) -ge 3 } | ForEach-Object { Get-Tx $ById[$_].Title })
    $mid = @($ids | Where-Object { (Get-Risk $_) -eq 2 } | ForEach-Object { Get-Tx $ById[$_].Title })
    if ($high.Count) { $txt += "`n`n" + (T 'Risco alto: ' 'High risk: ') + ($high -join ', ') + '.' }
    if ($mid.Count) { $txt += "`n`n" + (T 'Risco médio: ' 'Medium risk: ') + ($mid -join ', ') + '.' }
    $txt += "`n`n" + $(if ($ui.RestorePointToggle.IsChecked) { T 'Antes, cria um ponto de restauração. ' 'First it creates a restore point. ' } else { T 'Sem ponto de restauração (desligado). ' 'No restore point (turned off). ' }) + (T 'Tudo pode ser desfeito em Ferramentas > Desfazer ajustes.' 'Everything can be undone in Tools > Undo changes.')
    $State.Pending = @{ Ids = $ids; Extras = $ex }
    Show-Confirm (T 'Aplicar agora?' 'Apply now?') $txt (T 'Aplicar' 'Apply') {
        $p = $State.Pending
        if ($p.Extras.ContainsKey('Live')) { foreach ($id in @($p.Extras.Live)) { $c = $ui["tw_$id"]; if ($c -and -not $c.IsChecked) { $c.IsChecked = $true; Invoke-LiveToggle $c } } }
        $run = @()
        if ($ui.RestorePointToggle.IsChecked) { $run += 'RestorePoint' }
        $run += $p.Ids
        $extra = @{}
        if ($p.Extras.ContainsKey('RemoveAppx')) { $run += 'RemoveAppx'; $extra.RemoveNames = @($p.Extras.RemoveAppx) }
        if ($p.Extras.ContainsKey('RemoveOneDrive')) { $run += 'RemoveOneDrive' }
        if ($p.Extras.ContainsKey('Clean')) { $run += 'Clean'; $extra.CleanIds = @($p.Extras.Clean) }
        if ($p.Extras.ContainsKey('WuScan')) { $run += 'WuScan' }
        [void](Start-Run $run $extra 'apply')
    }
}
function Test-FromButton($Src, $Stop) {
    $o = $Src
    while ($o -and $o -ne $Stop) {
        if ($o -is [System.Windows.Controls.Primitives.ButtonBase]) { return $true }
        if ($o -is [System.Windows.FrameworkElement] -and $o.Name -like 'dtb_*') { return $true }
        if ($o -is [System.Windows.Media.Visual]) { $o = [System.Windows.Media.VisualTreeHelper]::GetParent($o) } else { $o = [System.Windows.LogicalTreeHelper]::GetParent($o) }
    }
    return $false
}
function Invoke-LiveToggle($Cb) {
    $id = $Cb.Name.Substring(3)
    $t = $ById[$id]
    $on = [bool]$Cb.IsChecked
    try {
        & $t.LiveSet $on
        Add-LogLine ('OK|{0}: {1}' -f (Get-Tx $t.Title), $(if ($on) { T 'ligado' 'on' } else { T 'desligado' 'off' }))
        if ($id -eq 'ClassicMenu') { Add-LogLine ('NOTE|' + (T 'O menu muda depois de reiniciar o Explorer (Ferramentas > Reiniciar o Explorer).' 'The menu changes after restarting Explorer (Tools > Restart Explorer).')) }
    } catch {
        $Cb.IsChecked = -not $on
        Add-LogLine ('ERRO|{0}: {1}' -f (Get-Tx $t.Title), $_.Exception.Message)
    }
}
function Start-StatusProbe {
    if (Test-Job 'status') { return }
    [void](Start-SXJob 'status' @() @{} { param($J) Complete-Status $J } $null $null)
}
function Complete-Status($J) {
    $s = $J.Res.States
    if (-not $s) { return }
    foreach ($k in @($s.Keys)) { Set-ItemState $k ([string]$s[$k]) }
    Update-ModeCounts
    Update-Selection
}

# ------------------------------- Meu PC -------------------------------
function Start-HwProbe {
    if (Test-Job 'hw') { return }
    [void](Start-SXJob 'hw' @() @{} { param($J) Show-Hw $J.Res.Hw } $null $null)
}
function Show-Hw($Rows) {
    $ui.HwList.Children.Clear()
    $lines = @()
    foreach ($r in @($Rows)) {
        if (-not $r) { continue }
        $g = New-Object System.Windows.Controls.Grid
        $g.Margin = New-Th 0 3 0 3
        $c1 = New-Object System.Windows.Controls.ColumnDefinition; $c1.Width = New-Object System.Windows.GridLength 120
        $c2 = New-Object System.Windows.Controls.ColumnDefinition
        $g.ColumnDefinitions.Add($c1); $g.ColumnDefinitions.Add($c2)
        $k = New-Object System.Windows.Controls.TextBlock
        $k.Text = [string]$r.K; $k.Foreground = Get-Brush '#7D838C'; $k.FontSize = 12
        $v = New-Object System.Windows.Controls.TextBlock
        $v.Text = [string]$r.V; $v.Foreground = Get-Brush '#C9CED6'; $v.FontSize = 12.5; $v.TextWrapping = 'Wrap'; $v.LineHeight = 19
        [System.Windows.Controls.Grid]::SetColumn($v, 1)
        [void]$g.Children.Add($k); [void]$g.Children.Add($v)
        [void]$ui.HwList.Children.Add($g)
        $lines += ('{0}: {1}' -f $r.K, ([string]$r.V -replace "`n", ' / '))
    }
    $State.HwText = $lines -join [Environment]::NewLine
}

# ------------------------------- apps -------------------------------
function Start-AppsProbe {
    if (Test-Job 'apps') { return }
    [void](Start-SXJob 'apps' @() @{} { param($J) $State.AppUpd = $J.Res.AppUpd; Set-AppStates $J.Res.Apps } $null $null)
}
# instalado e sem versao nova no winget: o botao fica "Atualizado" e travado
function Test-AppCurrent([string]$Id) {
    return ($State.AppUpd -is [hashtable]) -and $State.AppUpd.ContainsKey($Id) -and -not $State.AppUpd[$Id] -and ($State.AppStates -is [hashtable]) -and ([string]$State.AppStates[$Id] -eq 'yes')
}
function Set-AppStates($St) {
    if (-not $St) { return }
    $State.AppStates = $St
    $busy = Test-Busy
    foreach ($a in $AppList) {
        $b = $ui["ast_$($a.Id)"]; $tx = $ui["astx_$($a.Id)"]; $btn = $ui["inst_$($a.Id)"]
        if (-not $b) { continue }
        $btn.Style = $Window.Resources['GhostBtn']
        $checked = ($State.AppUpd -is [hashtable]) -and $State.AppUpd.ContainsKey($a.Id)
        switch ([string]$St[$a.Id]) {
            'yes' {
                $b.Visibility = 'Visible'
                if ($checked -and $State.AppUpd[$a.Id]) {
                    $b.Background = Get-Brush '#2A2417'; $tx.Foreground = Get-Brush '#E3BC6E'; $tx.Text = T 'ATUALIZAÇÃO DISPONÍVEL' 'UPDATE AVAILABLE'
                    $btn.Content = T 'Atualizar' 'Update'; $btn.Style = $Window.Resources['AccentBtn']
                } else {
                    $b.Background = Get-Brush '#14241C'; $tx.Foreground = Get-Brush '#7FD1A6'; $tx.Text = T 'INSTALADO' 'INSTALLED'
                    $btn.Content = if ($a.Url) { T 'Abrir site' 'Open site' } elseif ($checked) { [string][char]0x2713 + ' ' + (T 'Atualizado' 'Up to date') } else { T 'Atualizar' 'Update' }
                }
            }
            'part' { $b.Background = Get-Brush '#2A2417'; $tx.Foreground = Get-Brush '#E3BC6E'; $tx.Text = T 'PARCIAL' 'PARTIAL'; $b.Visibility = 'Visible'; $btn.Content = T 'Completar' 'Complete' }
            default { $b.Visibility = 'Collapsed'; $btn.Content = $(if ($a.Url) { T 'Abrir site' 'Open site' } else { T 'Instalar' 'Install' }) }
        }
        $btn.IsEnabled = -not $busy -and -not (Test-AppCurrent $a.Id)
        $btn.ToolTip = if (Test-AppCurrent $a.Id) { T 'Já está na versão mais nova do winget.' 'Already on the latest winget version.' } else { $null }
    }
}
function Invoke-AppInstall([string]$Id) {
    $a = $AppList | Where-Object { $_.Id -eq $Id } | Select-Object -First 1
    if (-not $a) { return }
    if ($a.Url) { try { Start-Process $a.Url } catch { }; return }
    if (Test-Busy) { Show-Info (T 'Um de cada vez' 'One at a time') (T 'Espere a instalação atual terminar para começar outra.' 'Wait for the current install to finish before starting another.'); return }
    $job = Start-Run @("Inst:$Id") @{} 'install'
    if ($job) { $State.Installing = $Id; $ui["inst_$Id"].Content = T 'Instalando...' 'Installing...' }
}
function Start-AppxProbe {
    if (Test-Job 'appx') { return }
    $State.AppxLoaded = $true
    [void](Start-SXJob 'appx' @() @{} { param($J) Build-RemoveList @($J.Res.Appx) } $null $null)
}
function Build-RemoveList([string[]]$Installed) {
    $ui.RemoveList.Children.Clear()
    $groups = [ordered]@{ ms = (T 'Apps da Microsoft' 'Microsoft apps'); xbox = 'Xbox'; third = (T 'Apps de terceiros' 'Third-party apps') }
    $any = $false
    foreach ($g in $groups.Keys) {
        $items = @(Get-SXRemovables | Where-Object { $_.Grp -eq $g } | Where-Object { $pat = $_.Name; @($Installed | Where-Object { $_ -like $pat }).Count -gt 0 })
        if ($items.Count -eq 0) { continue }
        $any = $true
        $h = New-Object System.Windows.Controls.TextBlock
        $h.Text = $groups[$g]; $h.Style = $Window.FindResource('SectionTitle'); $h.Margin = New-Th 2 14 0 6
        [void]$ui.RemoveList.Children.Add($h)
        if ($g -eq 'xbox') {
            $nt = New-Object System.Windows.Controls.TextBlock
            $nt.Text = T 'Os serviços do Xbox continuam: Game Pass, login e conquistas funcionam. Sem a Game Bar, o Win+G para de abrir.' 'Xbox services stay: Game Pass, sign-in and achievements keep working. Without the Game Bar, Win+G stops opening.'
            $nt.Style = $Window.FindResource('CardDesc'); $nt.Margin = New-Th 2 0 0 8
            [void]$ui.RemoveList.Children.Add($nt)
        }
        $wp = New-Object System.Windows.Controls.WrapPanel
        foreach ($it in $items) {
            $cb = New-Object System.Windows.Controls.CheckBox
            $cb.Style = $Window.FindResource('ChipCheck')
            $cb.Content = Get-Tx $it.Label
            $cb.Tag = $it.Name
            $cb.Margin = New-Th 0 0 6 6
            $cb.ToolTip = $(if ($it.Rec) { (T 'Faz parte da remoção recomendada. ' 'Part of the recommended removal. ') + $it.Name } else { $it.Name })
            [void]$wp.Children.Add($cb)
        }
        [void]$ui.RemoveList.Children.Add($wp)
    }
    if (-not $any) {
        $nt = New-Object System.Windows.Controls.TextBlock
        $nt.Text = T 'Nenhum app removível encontrado: o Windows já está limpo.' 'No removable apps found: Windows is already clean.'
        $nt.Foreground = Get-Brush '#7D838C'; $nt.Margin = New-Th 2 0 0 0
        [void]$ui.RemoveList.Children.Add($nt)
    }
}
function Get-RemoveSelection {
    @(foreach ($c in $ui.RemoveList.Children) {
        if ($c -is [System.Windows.Controls.WrapPanel]) { foreach ($cb in $c.Children) { if ($cb.IsChecked) { [string]$cb.Tag } } }
    })
}
function Start-Remove([string[]]$Names) {
    $State.PendingRemove = @($Names)
    $labels = @(Get-SXRemovables | Where-Object { $State.PendingRemove -contains $_.Name } | ForEach-Object { Get-Tx $_.Label })
    $list = if ($labels.Count -le 12) { $labels -join ', ' } else { (($labels | Select-Object -First 12) -join ', ') + ((T ' e mais {0}' ' and {0} more') -f ($labels.Count - 12)) }
    Show-Confirm (T 'Remover estes apps?' 'Remove these apps?') ($list + "`n`n" + (T 'Remove para todos os usuários e impede que voltem em novas contas. Dá para reinstalar pela Microsoft Store.' 'Removes them for all users and keeps them off new accounts. You can reinstall them from the Microsoft Store.')) (T 'Remover' 'Remove') {
        [void](Start-Run @('RemoveAppx') @{ RemoveNames = $State.PendingRemove } 'remove')
    }
}

# ------------------------------- limpeza -------------------------------
function Get-CleanBrowsers { @(foreach ($b in (Get-SXBrowsers)) { $c = $ui["br_$($b.Id)"]; if ($c -and $c.IsEnabled -and $c.IsChecked) { $b.Id } }) }
function Set-CleanSize([string]$Id, $Bytes, $Files) {
    $l = $ui["csz_$Id"]
    if (-not $l) { return }
    $State.Sizes[$Id] = [double]$Bytes
    $cat = $CleanCats | Where-Object { $_.Id -eq $Id } | Select-Object -First 1
    if ([double]$Bytes -lt 0) { $l.Text = T 'ao limpar' 'on cleanup'; $l.ToolTip = T 'O tamanho só é calculado na hora de limpar.' 'The size is only known when cleaning.' }
    elseif ($cat.Kind -eq 'drivers') { $l.Text = '{0}  |  {1} drivers' -f (Format-Size $Bytes), [int]$Files }
    elseif ([double]$Bytes -eq 0) { $l.Text = T 'vazio' 'empty' }
    else { $l.Text = '{0}  |  {1:N0} {2}' -f (Format-Size $Bytes), [int]$Files, (T 'arquivos' 'files') }
    $l.Foreground = Get-Brush '#9AA0A8'
}
function Update-CleanTotal {
    $sum = 0.0
    foreach ($c in $CleanCats) { if ($ui["cl_$($c.Id)"].IsChecked -and $State.Sizes.ContainsKey($c.Id) -and $State.Sizes[$c.Id] -gt 0) { $sum += $State.Sizes[$c.Id] } }
    $ui.CleanTotal.Text = $(if ($State.Sizes.Count) { (T 'Selecionado: {0}' 'Selected: {0}') -f (Format-Size $sum) } else { '' })
}
function Start-Analyze {
    if (Test-Job 'analyze') { return }
    if (Test-Busy) { return }
    $ids = @($CleanCats | ForEach-Object { $_.Id })
    foreach ($id in $ids) { $ui["csz_$id"].Text = '...' }
    $ui.BtnAnalyze.IsEnabled = $false
    $ui.CleanProgress.Value = 0
    [void](Start-SXJob 'analyze' @() @{ CleanIds = $ids; Browsers = @(Get-CleanBrowsers) } { param($J) Complete-Analyze $J } { param($J) Update-AnalyzeUi $J } $null)
}
function Update-AnalyzeUi($J) {
    $ui.CleanProgress.Value = [int]$J.Res.Progress
    if ($J.Res.Status) { $ui.CleanStatus.Text = [string]$J.Res.Status }
    $sz = $J.Res.Sizes; $fl = $J.Res.Files
    if ($sz) { foreach ($k in @($sz.Keys)) { Set-CleanSize $k $sz[$k] $(if ($fl) { $fl[$k] } else { 0 }) } }
}
function Complete-Analyze($J) {
    Update-AnalyzeUi $J
    $ui.CleanProgress.Value = 100
    $ui.BtnAnalyze.IsEnabled = -not (Test-Busy)
    $all = 0.0
    foreach ($v in $State.Sizes.Values) { if ($v -gt 0) { $all += $v } }
    $ui.CleanStatus.Text = (T 'Análise concluída: {0} no total. O que está marcado entra no Limpar selecionados.' 'Analysis complete: {0} in total. What is selected goes into Clean selected.') -f (Format-Size $all)
    Update-CleanTotal
}
function Show-Freed($Freed) {
    if (-not $Freed) { return }
    $sum = 0.0
    foreach ($k in @($Freed.Keys)) {
        $sum += [double]$Freed[$k]
        $l = $ui["csz_$k"]
        if ($l) { $l.Text = (T '{0} liberados' '{0} freed') -f (Format-Size ([double]$Freed[$k])); $l.Foreground = Get-Brush '#7FD1A6' }
        $State.Sizes.Remove($k)
    }
    $ui.CleanStatus.Text = (T 'Limpeza concluída: {0} liberados.' 'Cleanup complete: {0} freed.') -f (Format-Size $sum)
    $ui.CleanProgress.Value = 100
    Update-CleanTotal
}
function Start-Clean([string[]]$Ids) {
    [void](Start-Run @('Clean') @{ CleanIds = @($Ids); Browsers = @(Get-CleanBrowsers) } 'clean')
}

# ------------------------------- saude -------------------------------
$SevColors = @{ bad = '#E06C6C'; warn = '#E3BC6E'; info = '#8FB3E8'; ok = '#7FD1A6' }
function Start-Health {
    if (Test-Job 'health') { return }
    $ui.BtnHealthScan.IsEnabled = $false
    $ui.BtnHealthFixAll.IsEnabled = $false
    $ui.HealthList.Children.Clear()
    $ui.HealthProgress.Value = 0
    $ui.HomeHealth.Text = T 'Verificando...' 'Checking...'
    [void](Start-SXJob 'health' @() @{} { param($J) Complete-Health $J } { param($J) $ui.HealthProgress.Value = [int]$J.Res.Progress; if ($J.Res.Status) { $ui.HealthStatus.Text = [string]$J.Res.Status } } $null)
}
function Test-Fixable([string]$Fix) { return ($Fix -like 'Fix:*') -or ($Fix -and $ById.ContainsKey($Fix)) }
function Complete-Health($J) {
    $ui.BtnHealthScan.IsEnabled = $true
    $ui.HealthProgress.Value = 100
    $checks = @($J.Res.Checks | Where-Object { $_ })
    $ui.HealthList.Children.Clear()
    foreach ($c in $checks) {
        $b = New-Object System.Windows.Controls.Border
        $b.Style = $Window.FindResource('CardStatic')
        $g = New-Object System.Windows.Controls.Grid
        foreach ($w in 'Auto', '*', 'Auto') {
            $cd = New-Object System.Windows.Controls.ColumnDefinition
            $cd.Width = $(if ($w -eq '*') { New-Object System.Windows.GridLength 1, 'Star' } else { [System.Windows.GridLength]::Auto })
            $g.ColumnDefinitions.Add($cd)
        }
        $dot = New-Object System.Windows.Shapes.Ellipse
        $dot.Width = 8; $dot.Height = 8; $dot.Fill = Get-Brush $SevColors[[string]$c.Sev]; $dot.VerticalAlignment = 'Top'; $dot.Margin = New-Th 0 6 14 0
        $sp = New-Object System.Windows.Controls.StackPanel
        $sp.Margin = New-Th 0 0 16 0
        [System.Windows.Controls.Grid]::SetColumn($sp, 1)
        $tt = New-Object System.Windows.Controls.TextBlock
        $tt.Style = $Window.FindResource('CardTitle'); $tt.Text = [string]$c.Title; $tt.TextWrapping = 'Wrap'
        [void]$sp.Children.Add($tt)
        if ($c.Detail) { $dd = New-Object System.Windows.Controls.TextBlock; $dd.Style = $Window.FindResource('CardDesc'); $dd.Text = [string]$c.Detail; [void]$sp.Children.Add($dd) }
        [void]$g.Children.Add($dot); [void]$g.Children.Add($sp)
        if ($c.Fix) {
            $btn = New-Object System.Windows.Controls.Button
            $btn.Style = $Window.FindResource('GhostBtn'); $btn.VerticalAlignment = 'Center'; $btn.MinWidth = 96
            $btn.Content = $(if ($c.Fix -like 'Open:*') { T 'Abrir' 'Open' } elseif ($c.Fix -like 'Tab:*') { T 'Ver' 'View' } else { T 'Corrigir' 'Fix' })
            $btn.Tag = [string]$c.Fix
            $btn.Add_Click({ Invoke-HealthFix ([string]$this.Tag) })
            [System.Windows.Controls.Grid]::SetColumn($btn, 2)
            [void]$g.Children.Add($btn)
        }
        $b.Child = $g
        [void]$ui.HealthList.Children.Add($b)
    }
    $cnt = @{ bad = 0; warn = 0; info = 0; ok = 0 }
    foreach ($c in $checks) { $cnt[[string]$c.Sev]++ }
    $State.Fixable = @($checks | Where-Object { $_.Sev -in 'bad', 'warn' -and (Test-Fixable ([string]$_.Fix)) } | ForEach-Object { [string]$_.Fix } | Select-Object -Unique)
    $ui.BtnHealthFixAll.IsEnabled = @($State.Fixable).Count -gt 0 -and -not (Test-Busy)
    $sum = (T '{0} problemas  |  {1} avisos  |  {2} dicas  |  {3} em ordem' '{0} problems  |  {1} warnings  |  {2} tips  |  {3} OK') -f $cnt.bad, $cnt.warn, $cnt.info, $cnt.ok
    $ui.HealthStatus.Text = $sum
    $ui.HomeHealth.Text = $(if ($cnt.bad + $cnt.warn -eq 0) { (T 'Saúde: tudo em ordem.' 'Health: all good.') + '  ' + $sum } else { (T 'Saúde: ' 'Health: ') + $sum })
}
function Invoke-HealthFix([string]$Fix) {
    if ($Fix -like 'Open:*') { try { Start-Process $Fix.Substring(5) } catch { Add-LogLine ('WARN|' + $_.Exception.Message) }; return }
    if ($Fix -like 'Tab:*') { $n = $ui["nav_$($Fix.Substring(4))"]; if ($n) { $n.IsChecked = $true }; return }
    [void](Start-Run @($Fix) @{} 'fix' { Start-Health })
}

# ------------------------------- rede -------------------------------
function Show-NetResult($J) {
    $ui.act_NetTest.IsEnabled = $true
    $n = $J.Res.Net
    if (-not $n) { $ui.NetResult.Text = T 'O teste não terminou.' 'The test did not finish.'; return }
    if ($n.Error) { $ui.NetResult.Text = [string]$n.Error; return }
    $lines = @(((T 'Placa: {0}' 'Adapter: {0}') -f $n.Adapter), '')
    $warn = @()
    foreach ($p in @($n.Ping)) {
        if ($p.Avg -lt 0) { $lines += '{0,-11} {1}' -f $p.Name, (T 'sem resposta' 'no answer'); continue }
        $lines += ('{0,-11} {1,6} ms   min {2} / max {3}   jitter {4} ms   {5} {6}%' -f $p.Name, $p.Avg, $p.Min, $p.Max, $p.Jitter, (T 'perda' 'loss'), $p.Loss)
        if ($p.Loss -gt 0) { $warn += (T 'Perda de pacotes para {0}: confira cabo, Wi-Fi ou roteador.' 'Packet loss to {0}: check the cable, Wi-Fi or router.') -f $p.Name }
        if ($p.Jitter -gt 8) { $warn += (T 'Jitter alto para {0}: o ping varia muito (Wi-Fi ou rede ocupada).' 'High jitter to {0}: ping varies a lot (Wi-Fi or busy network).') -f $p.Name }
    }
    $lines += ''
    $lines += $(if ($n.Mbps -ge 0) { 'Download: {0} Mbps (Cloudflare)' -f $n.Mbps } else { 'Download: ' + (T 'não foi possível medir' 'could not measure') })
    if ($warn.Count) { $lines += ''; $lines += @($warn | Select-Object -Unique) }
    $ui.NetResult.Text = $lines -join "`n"
}
function Show-DnsResult($J) {
    $ui.act_DnsTest.IsEnabled = $true
    $rows = @($J.Res.Dns | Where-Object { $_ })
    if ($rows.Count -eq 0) { $ui.DnsResult.Text = T 'Sem resultado: confira a conexão.' 'No result: check your connection.'; return }
    $lines = foreach ($r in $rows) { '{0,-13} {1,-16} {2}' -f ($r.Name + $(if ($r.Current) { ' *' } else { '' })), $r.Ip, $(if ($r.Ms -lt 0) { T 'sem resposta' 'no answer' } else { '{0} ms' -f $r.Ms }) }
    $best = $rows | Where-Object { -not $_.Current -and $_.Ms -gt 0 } | Select-Object -First 1
    $now = $rows | Where-Object { $_.Current } | Select-Object -First 1
    $verdict = if (-not $best) { T 'Nenhum DNS público respondeu.' 'No public DNS answered.' }
               elseif ($now -and $now.Ms -gt 0 -and $best.Ms -gt $now.Ms * 0.85) { T 'Seu DNS atual (*) já é rápido: não precisa trocar.' 'Your current DNS (*) is already fast: no need to change.' }
               else { (T 'O mais rápido aqui é {0}. Clique em Usar o mais rápido para trocar.' 'The fastest here is {0}. Click Use the fastest to switch.') -f $best.Name }
    $ui.DnsResult.Text = (@($lines) -join "`n") + "`n`n" + $verdict + "`n" + (T 'DNS não muda o ping dos jogos: só o tempo para abrir sites e conectar.' 'DNS does not change game ping: only the time to open sites and connect.')
}

# ------------------------------- ferramentas -------------------------------
function Update-Ram {
    try {
        $s = [SXMem]::Status()
        $tot = [double]$s[0]; $av = [double]$s[1]
        $ui.RamText.Text = (T 'Em uso: {0} de {1} ({2}%)  |  livre: {3}' 'In use: {0} of {1} ({2}%)  |  free: {3}') -f (Format-Size ($tot - $av)), (Format-Size $tot), [int](100 * ($tot - $av) / [Math]::Max(1.0, $tot)), (Format-Size $av)
    } catch { }
}
function New-SXIconBitmap([int]$Size) {
    $bmp = New-Object System.Drawing.Bitmap $Size, $Size
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'
    $g.TextRenderingHint = 'AntiAliasGridFit'
    $g.Clear([System.Drawing.Color]::Transparent)
    $k = $Size / 256.0
    $dm = [single](116 * $k)
    $z = [single]0
    $far = [single]($Size - 1 - $dm)
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    $path.AddArc($z, $z, $dm, $dm, [single]180, [single]90); $path.AddArc($far, $z, $dm, $dm, [single]270, [single]90)
    $path.AddArc($far, $far, $dm, $dm, [single]0, [single]90); $path.AddArc($z, $far, $dm, $dm, [single]90, [single]90); $path.CloseFigure()
    $bg = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 17, 18, 21))
    $g.FillPath($bg, $path)
    $rgb = Get-SXHueRgb ([int]$Settings.Hue) 0.55 0.79
    $acc = [System.Drawing.Color]::FromArgb(255, $rgb[0], $rgb[1], $rgb[2])
    $font = New-Object System.Drawing.Font 'Segoe UI Semibold', ([single](112 * $k)), ([System.Drawing.FontStyle]::Regular), ([System.Drawing.GraphicsUnit]::Pixel)
    $sf = New-Object System.Drawing.StringFormat
    $sf.Alignment = 'Center'; $sf.LineAlignment = 'Center'
    $fg = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 244, 245, 247))
    $g.DrawString('SX', $font, $fg, (New-Object System.Drawing.RectangleF 0, ([single](-10 * $k)), $Size, $Size), $sf)
    $ab = New-Object System.Drawing.SolidBrush $acc
    $g.FillRectangle($ab, [single](78 * $k), [single](190 * $k), [single](100 * $k), [single][Math]::Max(1.0, 12 * $k))
    $ab.Dispose(); $fg.Dispose(); $font.Dispose(); $bg.Dispose(); $path.Dispose(); $g.Dispose()
    return $bmp
}
function Save-SXIcon([string]$Path) {
    $sizes = 256, 48, 32, 16
    $pngs = foreach ($s in $sizes) {
        $b = New-SXIconBitmap $s
        $ms = New-Object System.IO.MemoryStream
        $b.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png); $b.Dispose()
        , $ms.ToArray()
    }
    $fs = [IO.File]::Create($Path)
    $bw = New-Object System.IO.BinaryWriter $fs
    $bw.Write([uint16]0); $bw.Write([uint16]1); $bw.Write([uint16]$sizes.Count)
    $offset = 6 + 16 * $sizes.Count
    for ($i = 0; $i -lt $sizes.Count; $i++) {
        $d = if ($sizes[$i] -ge 256) { 0 } else { $sizes[$i] }
        $bw.Write([byte]$d); $bw.Write([byte]$d); $bw.Write([byte]0); $bw.Write([byte]0)
        $bw.Write([uint16]1); $bw.Write([uint16]32); $bw.Write([uint32]$pngs[$i].Length); $bw.Write([uint32]$offset)
        $offset += $pngs[$i].Length
    }
    foreach ($p in $pngs) { $bw.Write([byte[]]$p) }
    $bw.Close()
}
function Get-SXFullCode {
    # $SXFullSource vem do launcher (texto completo ja corrigido); sem ele, remonta a partir dos blocos
    if ($SXFullSource) { return $SXFullSource }
    $nl = [Environment]::NewLine
    return '# SXTh3us Tweaks v' + $SXConfig.Version + $nl + '$SXApp = {' + $SXApp.ToString() + '}' + $nl + $nl + '$SXLauncher = {' + $SXLauncher.ToString() + '}' + $nl + $nl + '& $SXLauncher' + $nl
}
function Install-SXShortcut {
    try {
        $dir = $SXConfig.InstallDir
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        $file = Join-Path $dir 'SXTh3us-Tweaks.ps1'
        [IO.File]::WriteAllText($file, (Get-SXFullCode), (New-Object System.Text.UTF8Encoding $true))
        $ico = Join-Path $dir 'SXTh3us.ico'
        Save-SXIcon $ico
        $exe = Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
        $ws = New-Object -ComObject WScript.Shell
        foreach ($d in @([Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('CommonPrograms'))) {
            if (-not $d) { continue }
            $lnk = $ws.CreateShortcut((Join-Path $d 'SXTh3us Tweaks.lnk'))
            $lnk.TargetPath = $exe
            $lnk.Arguments = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}"' -f $file
            $lnk.WorkingDirectory = $dir
            $lnk.IconLocation = "$ico,0"
            $lnk.Description = $SXConfig.AppName
            $lnk.Save()
        }
        Add-LogLine ('OK|' + ((T 'Cópia local em {0} e atalhos criados (área de trabalho e Iniciar)' 'Local copy at {0} and shortcuts created (desktop and Start)') -f $file))
        Show-Info (T 'Atalho criado' 'Shortcut created') (T 'Agora é só abrir pelo ícone SXTh3us Tweaks na área de trabalho ou no Iniciar. Para atualizar a cópia, rode a versão nova e clique em Criar de novo.' 'Now just open it from the SXTh3us Tweaks icon on the desktop or in Start. To update the copy, run the new version and click Create again.')
    } catch { Show-Info (T 'Não deu para criar o atalho' 'Could not create the shortcut') $_.Exception.Message }
}

# ------------------------------- conta -------------------------------
$WinlogonKey = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'
function Show-Account([bool]$First) {
    $State.AcctFirst = $First
    $ui.AcctNote.Visibility = 'Collapsed'
    $ui.AcctPw1.Clear(); $ui.AcctPw2.Clear()
    $ui.AcctSkip.Content = $(if ($First) { T 'Pular' 'Skip' } else { T 'Cancelar' 'Cancel' })
    $u = $null
    try { $u = Get-LocalUser -SID ([Security.Principal.WindowsIdentity]::GetCurrent().User) -ErrorAction Stop } catch { }
    $ok = [bool]$u
    $ui.AcctName.Text = $(if ($u) { $u.Name } else { $env:USERNAME })
    $ui.AcctFull.Text = $(if ($u) { [string]$u.FullName } else { '' })
    $msa = $ok -and ([string]$u.PrincipalSource -eq 'MicrosoftAccount')
    foreach ($c in 'AcctName', 'AcctFull', 'AcctSave') { $ui[$c].IsEnabled = $ok }
    foreach ($c in 'AcctPw1', 'AcctPw2') { $ui[$c].IsEnabled = $ok -and -not $msa }
    if (-not $ok) { Set-AcctNote (T 'Só funciona com contas locais deste PC.' 'Only works with local accounts on this PC.') }
    elseif ($msa) { Set-AcctNote (T 'Conta Microsoft: a senha é a da sua conta Microsoft e muda em account.microsoft.com.' 'Microsoft account: the password is your Microsoft account password and changes at account.microsoft.com.') }
    $ui.AcctOverlay.Visibility = 'Visible'
    [void]$ui.AcctName.Focus()
}
function Set-AcctNote([string]$Text) { $ui.AcctNote.Text = $Text; $ui.AcctNote.Visibility = 'Visible' }
function Close-Account {
    $ui.AcctPw1.Clear(); $ui.AcctPw2.Clear()
    $ui.AcctOverlay.Visibility = 'Collapsed'
    if ($State.AcctFirst) { try { Set-RegRaw 'HKLM:\SOFTWARE\SXTh3us' 'FirstRun' 0 } catch { } }
}
function Save-Account {
    $sid = [Security.Principal.WindowsIdentity]::GetCurrent().User
    $u = $null
    try { $u = Get-LocalUser -SID $sid -ErrorAction Stop } catch { Set-AcctNote $_.Exception.Message; return }
    $new = $ui.AcctName.Text.Trim()
    $full = $ui.AcctFull.Text.Trim()
    if (-not $new) { Set-AcctNote (T 'Digite um nome de usuário.' 'Type a user name.'); return }
    if ($new.Length -gt 20) { Set-AcctNote (T 'O nome de usuário pode ter no máximo 20 caracteres.' 'The user name can have at most 20 characters.'); return }
    if ($new -match '["/\\\[\]:;|=,+*?<>@]' -or $new -match '^[\s.]+$') { Set-AcctNote (T 'O nome não pode ter estes caracteres: " / \ [ ] : ; | = , + * ? < > @' 'The name cannot contain these characters: " / \ [ ] : ; | = , + * ? < > @'); return }
    if ($ui.AcctPw1.Password -ne $ui.AcctPw2.Password) { Set-AcctNote (T 'As senhas não conferem.' 'Passwords do not match.'); return }
    if ($new -ne $u.Name) {
        $other = $null
        try { $other = Get-LocalUser -Name $new -ErrorAction Stop } catch { }
        if ($other -and $other.SID.Value -ne $sid.Value) { Set-AcctNote (T 'Já existe outra conta com esse nome.' 'Another account already has that name.'); return }
    }
    try {
        $msgs = @()
        if ($new -ne $u.Name) {
            Rename-LocalUser -SID $sid -NewName $new -ErrorAction Stop
            if ([string](Get-RegValue $WinlogonKey 'DefaultUserName') -eq $u.Name) { Set-RegRaw $WinlogonKey 'DefaultUserName' $new 'String' }
            $msgs += (T 'Usuário: {0} -> {1}' 'User: {0} -> {1}') -f $u.Name, $new
        }
        if ($full -ne [string]$u.FullName) { Set-LocalUser -SID $sid -FullName $full -ErrorAction Stop; $msgs += (T 'Nome de exibição: {0}' 'Display name: {0}') -f $full }
        if ($ui.AcctPw1.IsEnabled -and $ui.AcctPw1.SecurePassword.Length -gt 0) {
            Set-LocalUser -SID $sid -Password $ui.AcctPw1.SecurePassword -ErrorAction Stop
            # com senha, o login automatico do instalador para de valer
            Set-RegRaw $WinlogonKey 'AutoAdminLogon' '0' 'String'
            foreach ($n in 'DefaultPassword', 'AutoLogonCount') { Remove-ItemProperty -LiteralPath $WinlogonKey -Name $n -ErrorAction SilentlyContinue }
            $msgs += T 'Senha definida (o login automático foi desligado)' 'Password set (automatic sign-in turned off)'
        }
        foreach ($m in $msgs) { Add-LogLine ('OK|' + $m) }
        Close-Account
        $State.AcctFirst = $false
        try { Set-RegRaw 'HKLM:\SOFTWARE\SXTh3us' 'FirstRun' 0 } catch { }
        if ($msgs.Count) {
            Show-Info (T 'Conta atualizada' 'Account updated') ((($msgs -join "`n") + "`n`n") + (T 'Vale a partir da próxima entrada no Windows. A pasta do usuário (C:\Users\...) continua com o nome antigo: o Windows nunca renomeia essa pasta, e isso não atrapalha nada.' 'It takes effect at the next Windows sign-in. The user folder (C:\Users\...) keeps the old name: Windows never renames it, and that is fine.'))
        }
    } catch { Set-AcctNote $_.Exception.Message }
    finally { $ui.AcctPw1.Clear(); $ui.AcctPw2.Clear() }
}

# ------------------------------- tema -------------------------------
function Set-SXAccent([int]$Hue) {
    $h = Get-SXAccentHex $Hue
    foreach ($k in 'Accent', 'AccentHover', 'AccentSoft', 'AccentText') { $Window.Resources[$k] = Get-Brush $h[$k] }
}
function Update-WallPreview {
    try {
        $bmp = New-SXWallpaper -W 480 -H 270 -Hue ([int]$Settings.Hue) -Style $Settings.WallStyle
        $ms = New-Object System.IO.MemoryStream
        $bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
        $bmp.Dispose()
        $ms.Position = 0
        $bi = New-Object System.Windows.Media.Imaging.BitmapImage
        $bi.BeginInit(); $bi.CacheOption = 'OnLoad'; $bi.StreamSource = $ms; $bi.EndInit(); $bi.Freeze()
        $ms.Dispose()
        $ui.WallPreview.Source = $bi
    } catch { Add-LogLine ('WARN|' + (T 'Prévia do wallpaper: ' 'Wallpaper preview: ') + $_.Exception.Message) }
}
# tema claro/escuro do Windows (ThSys) e dos apps (ThApp): 1 = claro
function Get-ThemeLight([string]$Key) {
    $v = Get-RegValue $SXPersonalize $(if ($Key -eq 'ThSys') { 'SystemUsesLightTheme' } else { 'AppsUseLightTheme' })
    if ($null -eq $v) { return 1 } else { return [int]$v }
}
function Set-ThemeLight([string]$Key, [int]$Light) {
    $name = if ($Key -eq 'ThSys') { 'SystemUsesLightTheme' } else { 'AppsUseLightTheme' }
    try {
        Set-RegRaw $SXPersonalize $name $Light
        [SXNative]::Broadcast('ImmersiveColorSet')
        $what = if ($Key -eq 'ThSys') { T 'Tema do Windows' 'Windows theme' } else { T 'Tema dos apps' 'App theme' }
        Add-LogLine ('OK|{0}: {1}' -f $what, $(if ($Light) { T 'claro' 'light' } else { T 'escuro' 'dark' }))
        if ($Key -eq 'ThSys' -and $Light -and $ui.AccentBar.IsChecked) { Add-LogLine ('NOTE|' + (T 'Com o tema do Windows claro, a cor não aparece na barra de tarefas nem no Iniciar.' 'With the light Windows theme, the color does not show on the taskbar or Start.')) }
    } catch { Add-LogLine ('ERRO|' + $_.Exception.Message) }
}
function Update-AccentUi {
    $ui.BtnAccentApply.Visibility = $(if ($ui.AccentBar.IsChecked -or $ui.AccentTitle.IsChecked) { 'Visible' } else { 'Collapsed' })
}
function Invoke-AccentToggle {
    $old = @([bool]$Settings.AccentBar, [bool]$Settings.AccentTitle)
    $Settings.AccentBar = [bool]$ui.AccentBar.IsChecked
    $Settings.AccentTitle = [bool]$ui.AccentTitle.IsChecked
    $id = if ($Settings.AccentBar -or $Settings.AccentTitle) { 'Accent' } else { 'AccentReset' }
    if (-not (Start-Run @($id) @{} 'action')) {
        $Settings.AccentBar = $old[0]; $Settings.AccentTitle = $old[1]
        $ui.AccentBar.IsChecked = $old[0]; $ui.AccentTitle.IsChecked = $old[1]
        return
    }
    Save-SXSettings
    Update-AccentUi
}
function Set-ThemeHue([int]$Hue, [bool]$MoveSlider) {
    $Settings.Hue = $Hue
    if ($MoveSlider -and $Hue -ge 0) { $State.SliderLock = $true; $ui.HueSlider.Value = $Hue; $State.SliderLock = $false }
    Set-SXAccent $Hue
    $PreviewTimer.Stop(); $PreviewTimer.Start()
}
function Set-Lang([string]$Lang) {
    if ($Settings.Lang -eq $Lang) { return }
    if (Test-Busy) {
        $ui.LangPt.IsChecked = ($Settings.Lang -eq 'pt'); $ui.LangEn.IsChecked = ($Settings.Lang -eq 'en')
        Show-Info (T 'Espere terminar' 'Wait for it to finish') (T 'Troque o idioma quando a tarefa atual acabar.' 'Change the language when the current task ends.')
        return
    }
    $Settings.Lang = $Lang
    Save-SXSettings
    $State.Reload = $true
    $State.ForceClose = $true
    $Window.Close()
}
# ------------------------------- busca -------------------------------
function ConvertTo-SearchText([string]$Text) {
    if (-not $Text) { return '' }
    $d = $Text.ToLowerInvariant().Normalize([Text.NormalizationForm]::FormD)
    $sb = New-Object System.Text.StringBuilder
    foreach ($ch in $d.ToCharArray()) { if ([Globalization.CharUnicodeInfo]::GetUnicodeCategory($ch) -ne 'NonSpacingMark') { [void]$sb.Append($ch) } }
    return $sb.ToString()
}
function New-SearchRow($Hit, [string]$TabName) {
    $b = [System.Windows.Controls.Button]::new()
    $b.Style = $Window.Resources['ResultBtn']
    $b.Tag = '{0}|{1}|{2}' -f $Hit.Kind, $Hit.Id, $Hit.Tab
    $g = [System.Windows.Controls.Grid]::new()
    $c1 = [System.Windows.Controls.ColumnDefinition]::new(); $c1.Width = [System.Windows.GridLength]::new(1, [System.Windows.GridUnitType]::Star)
    $c2 = [System.Windows.Controls.ColumnDefinition]::new(); $c2.Width = [System.Windows.GridLength]::Auto
    $g.ColumnDefinitions.Add($c1); $g.ColumnDefinitions.Add($c2)
    $sp = [System.Windows.Controls.StackPanel]::new(); $sp.Margin = New-Th 0 0 16 0
    $t1 = [System.Windows.Controls.TextBlock]::new(); $t1.Text = $Hit.Title; $t1.FontSize = 13.5; $t1.FontWeight = [System.Windows.FontWeights]::SemiBold; $t1.Foreground = Get-Brush '#E8EAED'
    $t2 = [System.Windows.Controls.TextBlock]::new(); $t2.Text = $Hit.Desc; $t2.FontSize = 12; $t2.Foreground = Get-Brush '#7D838C'; $t2.TextWrapping = 'Wrap'; $t2.Margin = New-Th 0 3 0 0
    [void]$sp.Children.Add($t1); [void]$sp.Children.Add($t2)
    $t3 = [System.Windows.Controls.TextBlock]::new(); $t3.Text = $TabName; $t3.FontSize = 11.5; $t3.VerticalAlignment = 'Center'
    $t3.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, 'Accent')
    [System.Windows.Controls.Grid]::SetColumn($t3, 1)
    [void]$g.Children.Add($sp); [void]$g.Children.Add($t3)
    $b.Content = $g
    $b.Add_Click({ Open-SearchHit ([string]$this.Tag) })
    return $b
}
function Update-Search {
    $q = $ui.SearchBox.Text.Trim()
    $ui.SearchHint.Visibility = $(if ($ui.SearchBox.Text) { 'Collapsed' } else { 'Visible' })
    if ($State.SearchNav) { return }
    $tab = if ($State.Tab) { $State.Tab } else { 'Home' }
    if (-not $q) {
        if ($ui.panel_Search.Visibility -eq 'Visible') { $ui.panel_Search.Visibility = 'Collapsed'; $ui["panel_$tab"].Visibility = 'Visible'; $State.SearchNav = $true; $ui["nav_$tab"].IsChecked = $true; $State.SearchNav = $false }
        return
    }
    $words = @((ConvertTo-SearchText $q) -split '\s+' | Where-Object { $_ })
    $tabName = @{}
    foreach ($d in $TabDefs) { $tabName[$d.Id] = Get-Tx $d.Nav }
    $hits = New-Object System.Collections.Generic.List[object]
    foreach ($t in $Catalog) {
        # procura em PT e EN: quem digita "power" no app em portugues tambem acha
        $hay = ConvertTo-SearchText ((@($t.Title) + @($t.Desc) + @($t.Info) + @($SXRisk[$t.Id] | Select-Object -Skip 1) + $tabName[$t.Tab]) -join ' ')
        if (@($words | Where-Object { -not $hay.Contains($_) }).Count -eq 0) { $hits.Add(@{ Kind = 'tw'; Id = $t.Id; Tab = $t.Tab; Title = (Get-Tx $t.Title); Desc = (Get-Tx $t.Desc) }) }
    }
    foreach ($a in $AppList) {
        $hay = ConvertTo-SearchText ((@($a.Name) + @($a.Desc) + @('app', $tabName['Apps'])) -join ' ')
        if (@($words | Where-Object { -not $hay.Contains($_) }).Count -eq 0) { $hits.Add(@{ Kind = 'app'; Id = $a.Id; Tab = 'Apps'; Title = $a.Name; Desc = (Get-Tx $a.Desc) }) }
    }
    $ui.SearchList.Children.Clear()
    foreach ($h in $hits) { [void]$ui.SearchList.Children.Add((New-SearchRow $h $tabName[$h.Tab])) }
    $ui.SearchTitle.Text = (T 'Busca: "{0}"' 'Search: "{0}"') -f $q
    $ui.SearchSub.Text = if ($hits.Count) { (T '{0} resultado(s). Clique para ir até o item.' '{0} result(s). Click to go to the item.') -f $hits.Count } else { T 'Nada encontrado. Tente outra palavra (ex.: energia, mouse, telemetria).' 'Nothing found. Try another word (e.g. power, mouse, telemetry).' }
    foreach ($d in $TabDefs) { $ui["panel_$($d.Id)"].Visibility = 'Collapsed' }
    $ui.panel_Search.Visibility = 'Visible'
    $ui.panel_Search.ScrollToTop()
    foreach ($d in $TabDefs) { $ui["nav_$($d.Id)"].IsChecked = $false }
}
function Open-SearchHit([string]$Tag) {
    $p = $Tag -split '\|'
    if ($p.Count -lt 3 -or -not $ui["nav_$($p[2])"]) { return }
    $ui["nav_$($p[2])"].IsChecked = $true
    if ($p[0] -eq 'app') { $ui.SegInstall.IsChecked = $true; $State.Flash = $ui["appc_$($p[1])"] } else { $State.Flash = $ui["card_$($p[1])"] }
    if (-not $State.Flash) { return }
    [void]$Window.Dispatcher.BeginInvoke([System.Windows.Threading.DispatcherPriority]::Loaded, [action]{
        $el = $State.Flash
        if (-not $el) { return }
        $el.BringIntoView()
        $el.SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty, 'Accent')
        $FlashTimer.Stop(); $FlashTimer.Start()
    })
}

function Show-Tab([string]$Id) {
    foreach ($d in $TabDefs) { $p = $ui["panel_$($d.Id)"]; if ($p) { $p.Visibility = $(if ($d.Id -eq $Id) { 'Visible' } else { 'Collapsed' }) } }
    $ui.panel_Search.Visibility = 'Collapsed'
    if ($ui.SearchBox.Text -and -not $State.SearchNav) { $State.SearchNav = $true; $ui.SearchBox.Text = ''; $State.SearchNav = $false }
    $State.Tab = $Id
    switch ($Id) {
        'Tools' { Update-Ram }
        'Theme' { if (-not $ui.WallPreview.Source) { Update-WallPreview } }
    }
}

# =============================== JANELA ===============================
$Settings = Read-SXSettings
$SXLang = $Settings.Lang
$RamGB = [int][Math]::Round((Get-CimInstance -ClassName Win32_ComputerSystem).TotalPhysicalMemory / 1GB)
$Catalog = @(Get-SXCatalog $RamGB)
$ById = @{}
foreach ($t in $Catalog) { $ById[$t.Id] = $t }
$TabIds = @($TabDefs | ForEach-Object { $_.Id })
$Sync = [hashtable]::Synchronized(@{ Queue = New-Object 'System.Collections.Concurrent.ConcurrentQueue[string]' })
$State = @{ Reload = $false; States = @{}; AppStates = $null; Extras = @{}; Sizes = @{}; Fixable = @(); HwText = '' }
[System.Windows.Threading.Dispatcher]::CurrentDispatcher.Add_UnhandledException({
    param($s, $e)
    $e.Handled = $true
    Add-LogLine ('ERRO|' + $e.Exception.Message)
})

do {
    $State.Reload = $false
    $State.ForceClose = $false
    $State.Started = $false
    $State.SliderLock = $false
    $State.AppxLoaded = $false
    $State.Installing = $null
    $State.Extras = @{}
    $State.Mode = 0
    $State.ModeSet = ''
    $State.Sizes = @{}
    $State.Fixable = @()
    $SXLang = $Settings.Lang
    $SecHeaders.Clear()
    $AppList = @(Get-SXApps)
    $CleanCats = @(Get-SXCleanCats)
    $xaml = New-SXXaml
    $Window = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader ([xml]$xaml)))
    $ui = @{}
    foreach ($m in [regex]::Matches($xaml, 'x:Name="([^"]+)"')) {
        $n = $m.Groups[1].Value
        if ($ui.ContainsKey($n)) { continue }
        $el = $Window.FindName($n)
        if ($el) { $ui[$n] = $el }
    }
    $Window.Title = $SXTitle
    $ui.VersionText.Text = "v$($SXConfig.Version)"
    try {
        $ib = New-SXIconBitmap 64
        $ims = New-Object System.IO.MemoryStream
        $ib.Save($ims, [System.Drawing.Imaging.ImageFormat]::Png); $ib.Dispose(); $ims.Position = 0
        $Window.Icon = [System.Windows.Media.Imaging.BitmapFrame]::Create($ims, 'None', 'OnLoad')
    } catch { }
    Set-SXAccent ([int]$Settings.Hue)

    # a janela nunca passa do tamanho util da tela (ex.: 1080p com escala de 125%)
    $wa = [System.Windows.SystemParameters]::WorkArea
    if ($Window.Height -gt $wa.Height - 24) { $Window.Height = [Math]::Max($Window.MinHeight, $wa.Height - 24) }
    if ($Window.Width -gt $wa.Width - 24) { $Window.Width = [Math]::Max($Window.MinWidth, $wa.Width - 24) }

    # ---- janela ----
    $Window.Add_SourceInitialized({ try { [SXNative]::StyleWindow((New-Object System.Windows.Interop.WindowInteropHelper $Window).Handle, 0x00322D2A) } catch { } })
    $ui.BtnMin.Add_Click({ $Window.WindowState = 'Minimized' })
    $ui.BtnMax.Add_Click({ $Window.WindowState = $(if ($Window.WindowState -eq 'Maximized') { 'Normal' } else { 'Maximized' }) })
    $ui.BtnClose.Add_Click({ $Window.Close() })
    $Window.Add_StateChanged({
        $max = $Window.WindowState -eq 'Maximized'
        $Window.Content.Margin = $(if ($max) { New-Th 7 7 7 7 } else { New-Th 0 0 0 0 })
        $ui.BtnMax.Content = $(if ($max) { [string][char]0xE923 } else { [string][char]0xE922 })
    })
    $Window.Add_KeyDown({ param($s, $e)
        if ($e.Key -eq 'Escape') { $ui.Overlay.Visibility = 'Collapsed'; if ($ui.SearchBox.Text) { $ui.SearchBox.Text = '' } }
        elseif ($e.Key -eq 'F' -and [System.Windows.Input.Keyboard]::Modifiers -eq 'Control') { [void]$ui.SearchBox.Focus(); $e.Handled = $true }
    })
    $Window.Add_Closing({ param($s, $e)
        if ((Test-Busy) -and -not $State.ForceClose) {
            $e.Cancel = $true
            Show-Dialog (T 'Ainda trabalhando' 'Still working') (T 'Fechar agora pode deixar a tarefa pela metade. Espere terminar (acompanhe no console).' 'Closing now may leave the task half done. Wait for it to finish (follow it in the console).') @(
                @{ Text = (T 'Fechar mesmo assim' 'Close anyway'); Style = 'TextBtn'; Action = { $State.ForceClose = $true; $Window.Close() } }
                @{ Text = (T 'Esperar' 'Wait'); Style = 'PrimaryBtn' }
            )
        }
    })
    $Window.Add_Closed({ $Timer.Stop(); $PreviewTimer.Stop(); $FlashTimer.Stop(); Stop-SXJobs; Save-SXSettings })

    $Timer = New-Object System.Windows.Threading.DispatcherTimer
    $Timer.Interval = [TimeSpan]::FromMilliseconds(100)
    $Timer.Add_Tick({ Invoke-JobTick })
    $PreviewTimer = New-Object System.Windows.Threading.DispatcherTimer
    $PreviewTimer.Interval = [TimeSpan]::FromMilliseconds(160)
    $PreviewTimer.Add_Tick({ $PreviewTimer.Stop(); Update-WallPreview; Save-SXSettings })

    # ---- navegacao e idioma ----
    foreach ($d in $TabDefs) { $ui["nav_$($d.Id)"].Add_Checked({ Show-Tab $this.Name.Substring(4) }) }
    $ui.LangPt.IsChecked = ($Settings.Lang -eq 'pt')
    $ui.LangEn.IsChecked = ($Settings.Lang -eq 'en')
    $ui.LangPt.Add_Click({ Set-Lang 'pt' })
    $ui.LangEn.Add_Click({ Set-Lang 'en' })

    # ---- busca ----
    $FlashTimer = New-Object System.Windows.Threading.DispatcherTimer
    $FlashTimer.Interval = [TimeSpan]::FromMilliseconds(1800)
    $FlashTimer.Add_Tick({ $FlashTimer.Stop(); if ($State.Flash) { $State.Flash.ClearValue([System.Windows.Controls.Border]::BorderBrushProperty); $State.Flash = $null } })
    $State.Tab = 'Home'
    $State.SearchNav = $false
    $ui.SearchBox.Add_TextChanged({ Update-Search })

    # ---- modos ----
    foreach ($m in $ModeDefs) { $ui["hm_$($m.Lvl)"].Add_Click({ Select-Mode ([int]$this.Name.Substring(3)) }) }

    # ---- cards de ajuste ----
    foreach ($t in $Catalog) {
        $cb = $ui["tw_$($t.Id)"]
        if (-not $cb) { continue }
        if ($t.Live) {
            try { $cb.IsChecked = [bool](& $t.LiveGet) } catch { }
            $cb.Add_Click({ Invoke-LiveToggle $this })
        } else {
            $cb.Add_Click({ Update-Selection })
        }
        $ui["card_$($t.Id)"].Add_MouseLeftButtonUp({ param($s, $e)
            if (Test-FromButton $e.OriginalSource $s) { return }
            $id = [string]$s.Tag
            $c = $ui["tw_$id"]
            if (-not $c.IsEnabled) { return }
            $c.IsChecked = -not [bool]$c.IsChecked
            if ($ById[$id].Live) { Invoke-LiveToggle $c } else { Update-Selection }
        })
        $dt = $ui["dt_$($t.Id)"]
        if ($dt) {
            $dt.Add_Click({
                $b = $ui['dtb_' + $this.Name.Substring(3)]
                $open = $b.Visibility -ne 'Visible'
                $b.Visibility = $(if ($open) { 'Visible' } else { 'Collapsed' })
                $this.Content = $(if ($open) { T 'Ocultar detalhes ▴' 'Hide details ▴' } else { T 'Detalhes técnicos ▾' 'Technical details ▾' })
            })
        }
        if ($t.Choices) {
            $n = @($t.Choices).Count
            for ($i = 0; $i -lt $n; $i++) {
                $r = $ui["opt_$($t.Id)_$i"]
                if (-not $r) { continue }
                $r.Add_Click({
                    $mm = [regex]::Match($this.Name, '^opt_(.+)_(\d+)$')
                    $id = $mm.Groups[1].Value
                    $it = $ById[$id]
                    $val = $it.Choices[[int]$mm.Groups[2].Value].Value
                    $Settings.Choices[$id] = $val
                    Save-SXSettings
                    if (-not $it.Live) {
                        $st = Get-TweakState $it $val
                        Set-ItemState $id $st
                        if ($st -notin 'on', 'na') { $ui["tw_$id"].IsChecked = $true; Update-Selection }
                    }
                })
            }
        }
    }
    foreach ($tab in 'Perf', 'Privacy', 'Interface', 'Net') {
        $ui["all_$tab"].Add_Click({
            $tb = $this.Name.Substring(4)
            foreach ($t in ($Catalog | Where-Object { $_.Tab -eq $tb -and -not $_.Live -and $_.Level -in 1, 2 })) {
                $c = $ui["tw_$($t.Id)"]
                if ($c.IsEnabled -and $State.States[$t.Id] -ne 'on') { $c.IsChecked = $true }
            }
            Update-Selection
        })
        $ui["none_$tab"].Add_Click({
            $tb = $this.Name.Substring(5)
            foreach ($t in ($Catalog | Where-Object { $_.Tab -eq $tb -and -not $_.Live })) { $ui["tw_$($t.Id)"].IsChecked = $false }
            Update-Selection
        })
    }
    foreach ($k in @($State.States.Keys)) { Set-ItemState $k ([string]$State.States[$k]) }
    Update-ModeCounts

    # ---- barra de acao ----
    $ui.BtnConsole.Add_Click({ Show-Console ($ui.ConsoleHost.Visibility -ne 'Visible') })
    $ui.BtnOpenLogs.Add_Click({ Open-Folder $LogDir })
    $ui.BtnClearLog.Add_Click({ $ui.LogPara.Inlines.Clear() })
    $ui.BtnClearSel.Add_Click({
        foreach ($t in $Catalog) { if (-not $t.Live) { $c = $ui["tw_$($t.Id)"]; if ($c) { $c.IsChecked = $false } } }
        $State.Extras = @{}
        Clear-Mode
        $ui.StatusText.Text = ''
        Update-Selection
    })
    $ui.BtnApply.Add_Click({ Invoke-Apply })
    Update-Selection

    # ---- inicio ----
    $ui.BtnHomeHealth.Add_Click({ $ui.nav_Health.IsChecked = $true; Start-Health })
    $ui.BtnCopyHw.Add_Click({
        if (-not $State.HwText) { return }
        try { [System.Windows.Clipboard]::SetText($State.HwText); $ui.StatusText.Text = T 'Configuração do PC copiada.' 'PC specs copied.' } catch { $ui.StatusText.Text = $_.Exception.Message }
    })

    # ---- rede ----
    $ui.act_NetTest.Add_Click({
        if (Test-Job 'net') { return }
        $ui.NetResult.Visibility = 'Visible'
        $ui.NetResult.Text = T 'Testando...' 'Testing...'
        $ui.act_NetTest.IsEnabled = $false
        [void](Start-SXJob 'net' @() @{} { param($J) Show-NetResult $J } { param($J) if ($J.Res.Status) { $ui.NetResult.Text = [string]$J.Res.Status } } $null)
    })
    $ui.act_DnsTest.Add_Click({
        if (Test-Job 'dnstest') { return }
        $ui.DnsResult.Visibility = 'Visible'
        $ui.DnsResult.Text = T 'Testando...' 'Testing...'
        $ui.act_DnsTest.IsEnabled = $false
        [void](Start-SXJob 'dnstest' @() @{} { param($J) Show-DnsResult $J } { param($J) if ($J.Res.Status) { $ui.DnsResult.Text = [string]$J.Res.Status } } $null)
    })
    $ui.BtnDnsApply.Add_Click({ [void](Start-Run @('DnsBest') @{} 'action') })
    $ui.BtnDnsReset.Add_Click({ [void](Start-Run @('DnsReset') @{} 'action') })

    # ---- apps ----
    foreach ($a in $AppList) { $ui["inst_$($a.Id)"].Add_Click({ Invoke-AppInstall $this.Name.Substring(5) }) }
    if ($State.AppStates) { Set-AppStates $State.AppStates }
    $ui.SegInstall.Add_Checked({ $ui.AppsInstall.Visibility = 'Visible'; $ui.AppsRemove.Visibility = 'Collapsed' })
    $ui.SegRemove.Add_Checked({ $ui.AppsInstall.Visibility = 'Collapsed'; $ui.AppsRemove.Visibility = 'Visible'; if (-not $State.AppxLoaded) { Start-AppxProbe } })
    $ui.act_RemoveRec.Add_Click({ Start-Remove @(Get-SXRemovables | Where-Object { $_.Rec } | ForEach-Object { $_.Name }) })
    $ui.BtnRemoveSel.Add_Click({
        $sel = @(Get-RemoveSelection)
        if ($sel.Count -eq 0) { Show-Info (T 'Nada marcado' 'Nothing selected') (T 'Marque os apps que quer remover na lista.' 'Select the apps you want to remove in the list.'); return }
        Start-Remove $sel
    })
    $ui.act_RemoveOneDrive.Add_Click({
        Show-Confirm (T 'Remover o OneDrive?' 'Remove OneDrive?') (T 'Desinstala o OneDrive e impede que ele volte sozinho. Arquivos que estão no PC ficam onde estão; o que está só na nuvem continua na nuvem.' 'Uninstalls OneDrive and keeps it from coming back. Files on the PC stay where they are; cloud-only files stay in the cloud.') (T 'Remover' 'Remove') {
            [void](Start-Run @('RemoveOneDrive') @{} 'remove')
        }
    })

    # ---- tema ----
    $State.SliderLock = $true
    $ui.HueSlider.Value = $(if ([int]$Settings.Hue -ge 0) { [int]$Settings.Hue } else { 215 })
    $State.SliderLock = $false
    $ui.HueSlider.Add_ValueChanged({ if (-not $State.SliderLock) { Set-ThemeHue ([int]$ui.HueSlider.Value) $false } })
    foreach ($k in @($ui.Keys | Where-Object { $_ -like 'sw_*' })) { $ui[$k].Add_Click({ Set-ThemeHue ([int]$this.Tag) $true }) }
    foreach ($s in 'Rings', 'Waves', 'Hex', 'Aurora', 'Minimal') {
        $ui["ws_$s"].IsChecked = ($Settings.WallStyle -eq $s)
        $ui["ws_$s"].Add_Click({ $Settings.WallStyle = $this.Name.Substring(3); $PreviewTimer.Stop(); $PreviewTimer.Start() })
    }
    foreach ($k in 'ThSys', 'ThApp') {
        $light = (Get-ThemeLight $k) -eq 1
        $ui["${k}_0"].IsChecked = -not $light
        $ui["${k}_1"].IsChecked = $light
        foreach ($i in 0, 1) { $ui["${k}_$i"].Add_Click({ $p = $this.Name -split '_'; Set-ThemeLight $p[0] ([int]$p[1]) }) }
    }
    $ui.AccentBar.IsChecked = [bool]$Settings.AccentBar
    $ui.AccentTitle.IsChecked = [bool]$Settings.AccentTitle
    foreach ($k in 'AccentBar', 'AccentTitle') {
        $ui[$k].Add_Click({ Invoke-AccentToggle })
        $ui["tc_$k"].Add_MouseLeftButtonUp({ param($s, $e)
            if (Test-FromButton $e.OriginalSource $s) { return }
            $c = $ui[[string]$s.Tag]
            if (-not $c.IsEnabled) { return }
            $c.IsChecked = -not [bool]$c.IsChecked
            Invoke-AccentToggle
        })
    }
    $ui.BtnAccentApply.Add_Click({ Save-SXSettings; [void](Start-Run @('Accent') @{} 'action') })
    Update-AccentUi
    $ui.BtnApplyWall.Add_Click({ Save-SXSettings; [void](Start-Run @('Wallpaper') @{} 'action') })

    # ---- limpeza ----
    foreach ($b in (Get-SXBrowsers)) {
        $c = $ui["br_$($b.Id)"]
        if (-not $c) { continue }
        $has = Test-Path -LiteralPath $b.Data
        $c.IsEnabled = $has
        $c.IsChecked = $has
        if (-not $has) { $c.ToolTip = T 'Não encontrado neste PC' 'Not found on this PC' }
    }
    foreach ($c in $CleanCats) {
        $ui["cl_$($c.Id)"].IsChecked = [bool]$c.All
        $ui["cl_$($c.Id)"].Add_Click({ Update-CleanTotal })
        $ui["clc_$($c.Id)"].Add_MouseLeftButtonUp({ param($s, $e)
            if (Test-FromButton $e.OriginalSource $s) { return }
            $cb = $ui["cl_$([string]$s.Tag)"]
            $cb.IsChecked = -not [bool]$cb.IsChecked
            Update-CleanTotal
        })
    }
    $ui.BtnAnalyze.Add_Click({ Start-Analyze })
    $ui.BtnCleanAll.Add_Click({
        Show-Confirm (T 'Limpar tudo?' 'Clean all?') ((T 'Limpa só o que é seguro: temporários, Lixeira, downloads do Windows Update, Otimização de Entrega, Prefetch, shaders, miniaturas, relatórios de erro, despejos de memória, logs, componentes antigos do Windows e o cache dos navegadores marcados.' 'Cleans only what is safe: temp files, Recycle Bin, Windows Update downloads, Delivery Optimization, Prefetch, shaders, thumbnails, error reports, memory dumps, logs, old Windows components and the cache of the selected browsers.') + "`n`n" + (T 'Não mexe em histórico, cookies, senhas nem nos seus arquivos. Confira a Lixeira antes. Pode levar alguns minutos.' 'Does not touch history, cookies, passwords or your files. Check the Recycle Bin first. It may take a few minutes.')) (T 'Limpar' 'Clean') {
            Start-Clean @($CleanCats | Where-Object { $_.All } | ForEach-Object { $_.Id })
        }
    })
    $ui.BtnCleanSel.Add_Click({
        $ids = @($CleanCats | Where-Object { $ui["cl_$($_.Id)"].IsChecked } | ForEach-Object { $_.Id })
        if ($ids.Count -eq 0) { Show-Info (T 'Nada marcado' 'Nothing selected') (T 'Marque o que quer limpar.' 'Select what you want to clean.'); return }
        $State.PendingClean = $ids
        $manual = @($CleanCats | Where-Object { -not $_.All -and $ids -contains $_.Id } | ForEach-Object { Get-Tx $_.Title })
        $txt = (T '{0} itens marcados.' '{0} items selected.') -f $ids.Count
        if ($manual.Count) { $txt += "`n`n" + (T 'Atenção, estes não têm volta: ' 'Careful, these cannot be undone: ') + ($manual -join ', ') + '.' }
        Show-Confirm (T 'Limpar selecionados?' 'Clean selected?') $txt (T 'Limpar' 'Clean') { Start-Clean $State.PendingClean }
    })
    Update-CleanTotal

    # ---- saude ----
    $ui.BtnHealthScan.Add_Click({ Start-Health })
    $ui.BtnHealthFixAll.Add_Click({
        $fx = @($State.Fixable)
        if ($fx.Count -eq 0) { return }
        $State.PendingFix = $fx
        Show-Confirm (T 'Corrigir tudo?' 'Fix all?') ((T '{0} correções. Cada uma volta o item ao padrão recomendado e fica registrada para o Desfazer.' '{0} fixes. Each one restores the item to the recommended default and is recorded for Undo.') -f $fx.Count) (T 'Corrigir' 'Fix') {
            [void](Start-Run $State.PendingFix @{} 'fix' { Start-Health })
        }
    })

    # ---- ferramentas ----
    $ui.act_RamClean.Add_Click({ [void](Start-Run @('RamClean') @{} 'action') })
    $ui.act_RestartExplorer.Add_Click({ [void](Start-Run @('RestartExplorer') @{} 'action') })
    $ui.act_OptimizeDrive.Add_Click({ [void](Start-Run @('OptimizeDrive') @{} 'action') })
    $ui.act_WuScan.Add_Click({ try { Start-Process 'ms-settings:windowsupdate-action' } catch { } })
    $ui.act_Repair.Add_Click({
        Show-Confirm (T 'Reparar o Windows?' 'Repair Windows?') (T 'Roda o DISM e o SFC. Leva de 10 a 30 minutos e usa a internet. Dá para usar o PC enquanto isso.' 'Runs DISM and SFC. Takes 10 to 30 minutes and uses the internet. You can keep using the PC meanwhile.') (T 'Reparar' 'Repair') {
            [void](Start-Run @('Repair') @{} 'action')
        }
    })
    $ui.act_RestorePointNow.Add_Click({ [void](Start-Run @('RestorePoint') @{} 'action') })
    $ui.act_Account.Add_Click({ Show-Account $false })
    $ui.act_Shortcut.Add_Click({ Install-SXShortcut })
    $ui.act_Revert.Add_Click({
        Show-Confirm (T 'Desfazer ajustes?' 'Undo changes?') (T 'Volta tudo que o SXTh3us mudou neste PC para como era antes, do mais novo para o mais antigo. Apps removidos e arquivos limpos não voltam.' 'Restores everything SXTh3us changed on this PC to how it was, newest first. Removed apps and cleaned files do not come back.') (T 'Desfazer' 'Undo') {
            [void](Start-Run @('Revert') @{} 'action')
        }
    })
    $ui.act_Logs.Add_Click({ Open-Folder $LogDir })
    $ui.AcctSave.Add_Click({ Save-Account })
    $ui.AcctSkip.Add_Click({ Close-Account })

    # ---- sobre ----
    $ui.BtnGitHub.Add_Click({
        if ($SXConfig.GitHubUrl) { try { Start-Process $SXConfig.GitHubUrl } catch { } }
        else { Show-Info 'GitHub' (T 'O link do repositório ainda não foi configurado nesta versão.' 'The repository link has not been set in this version yet.') }
    })
    $ui.BtnDataDir.Add_Click({ Open-Folder $SXConfig.DataDir })

    # ---- primeira exibicao: sondagens (so leitura) e conta do primeiro uso ----
    $Window.Add_ContentRendered({
        if ($State.Started) { return }
        $State.Started = $true
        Start-StatusProbe
        Start-HwProbe
        Start-AppsProbe
        if (-not $State.Welcomed) {
            $State.Welcomed = $true
            Add-LogLine ('STEP|' + "$SXTitle")
            Add-LogLine ('INFO|' + (T 'Passe o mouse sobre um item para ver exatamente o que ele muda.' 'Hover any item to see exactly what it changes.'))
        }
        if ((Get-RegValue 'HKLM:\SOFTWARE\SXTh3us' 'FirstRun') -eq 1) { Show-Account $true }
    })

    $Timer.Start()
    [void]$Window.ShowDialog()
    $Timer.Stop()
} while ($State.Reload)

} catch {
    $sxErr = "Falha ao iniciar o SXTh3us Tweaks:`n`n$($_.Exception.Message)`n`n$($_.InvocationInfo.PositionMessage)"
    try { [void][System.Windows.MessageBox]::Show($sxErr, 'SXTh3us Tweaks', 'OK', 'Error') } catch { Write-Host $sxErr -ForegroundColor Red }
}
}

# =============================== INICIALIZACAO ===============================
# Garante: Administrador + Windows PowerShell 5.1 (WPF) de 64 bits + thread STA + texto em UTF-8.
# So ASCII neste bloco: ele e usado para remontar o script quando o texto chega com acentos quebrados.
$SXLauncher = {
    $sxPrincipal = New-Object Security.Principal.WindowsPrincipal ([Security.Principal.WindowsIdentity]::GetCurrent())
    $sxReady = $sxPrincipal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator) -and
               ([Threading.Thread]::CurrentThread.GetApartmentState() -eq 'STA') -and
               ($PSVersionTable.PSEdition -ne 'Core') -and
               ([Environment]::Is64BitProcess -or -not [Environment]::Is64BitOperatingSystem)
    $sxNl = [Environment]::NewLine
    $SXFullSource = '# SXTh3us Tweaks - https://github.com/SXTheus/SXTh3us-Tweaks' + $sxNl + '$SXApp = {' + $SXApp.ToString() + '}' + $sxNl + $sxNl +
                    '$SXLauncher = {' + $SXLauncher.ToString() + '}' + $sxNl + $sxNl + '& $SXLauncher' + $sxNl
    if ($SXApp.ToString() -match '\u00C3[\u00A0-\u00BF]') {
        # o texto chegou decodificado como Latin-1 (acentos quebrados): recupera os bytes UTF-8 originais
        $sxReady = $false
        $SXFullSource = [Text.Encoding]::UTF8.GetString([Text.Encoding]::GetEncoding(28591).GetBytes($SXFullSource))
    }
    $sxFile = $SXLauncher.File
    if ($sxFile -and (Test-Path -LiteralPath $sxFile)) {
        $sxBytes = [IO.File]::ReadAllBytes($sxFile)
        $sxHasBom = $sxBytes.Length -ge 3 -and $sxBytes[0] -eq 0xEF -and $sxBytes[1] -eq 0xBB -and $sxBytes[2] -eq 0xBF
        if (-not $sxHasBom) {
            # arquivo sem BOM: o PowerShell 5.1 leu como ANSI. Relanca a partir do texto lido como UTF-8.
            $sxText = [IO.File]::ReadAllText($sxFile, [Text.Encoding]::UTF8)
            if ($sxText.Contains('$SXApp = {') -and $sxText.Contains('$SXLauncher = {')) { $sxReady = $false; $SXFullSource = $sxText }
        }
    }

    if ($sxReady) {
        # copia temporaria criada pela elevacao: ja esta na memoria, pode apagar
        if ($sxFile -and ([IO.Path]::GetFileName($sxFile) -like 'SXTh3us-Tweaks-*.ps1') -and
            $sxFile.StartsWith([IO.Path]::GetTempPath(), [StringComparison]::OrdinalIgnoreCase)) {
            Remove-Item -LiteralPath $sxFile -Force -ErrorAction SilentlyContinue
        }
        # so para este processo (os threads do painel carregam modulos do Windows)
        try { Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force -ErrorAction Stop } catch { }
        & $SXApp
    } else {
        $sxTemp = Join-Path ([IO.Path]::GetTempPath()) ('SXTh3us-Tweaks-{0}.ps1' -f [guid]::NewGuid().ToString('N').Substring(0, 8))
        [IO.File]::WriteAllText($sxTemp, $SXFullSource, (New-Object Text.UTF8Encoding $true))
        $sxPs = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
        if ([Environment]::Is64BitOperatingSystem -and -not [Environment]::Is64BitProcess) { $sxPs = "$env:SystemRoot\Sysnative\WindowsPowerShell\v1.0\powershell.exe" }
        $sxArgs = '-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "{0}"' -f $sxTemp
        try {
            Start-Process -FilePath $sxPs -ArgumentList $sxArgs -Verb RunAs
            Write-Host 'SXTh3us Tweaks: abrindo o painel como Administrador...' -ForegroundColor Cyan
        } catch {
            Remove-Item -LiteralPath $sxTemp -Force -ErrorAction SilentlyContinue
            Write-Host 'Elevacao cancelada: o painel precisa de Administrador.' -ForegroundColor Red
        }
    }
}
& $SXLauncher
