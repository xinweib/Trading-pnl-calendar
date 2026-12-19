//+------------------------------------------------------------------+
//|                                                 PnL Calendar.mq5 |
//|  Dashboard EA: monthly P&L calendar of closed trades, drawn on a |
//|  canvas. Stats cards, weekly totals, $ / R toggle, dark mode.    |
//|  Click a day to see its stats, symbols and every trade with its  |
//|  comment. The EA does not trade.                                 |
//+------------------------------------------------------------------+
#property version     "2.1"
#property description "P&L calendar dashboard with $ / R toggle, stats cards and day details."

#include <Generic\HashMap.mqh>
#include <Canvas\Canvas.mqh>

enum ENUM_THEME
  {
   THEME_LIGHT    = 0,  // Light
   THEME_DARK     = 1,  // Dark
   THEME_MIDNIGHT = 2,  // Midnight
   THEME_FOREST   = 3,  // Forest
   THEME_PAPER    = 4,  // Paper
   THEME_TERMINAL = 5   // Terminal
  };

enum ENUM_MINI_POS
  {
   MINI_TOP    = 0,   // Top of the chart
   MINI_BOTTOM = 1    // Bottom of the chart
  };

enum ENUM_R_SOURCE
  {
   R_FROM_SL = 0,   // Initial stop loss of each trade
   R_FIXED   = 1    // Fixed amount per trade
  };

//--- inputs
input group "Filters"
input long   InpMagic          = -1;     // Magic number filter (-1 = all)
input string InpSymbol         = "";     // Symbol filter (empty = all)
input int    InpDayShiftHours  = 0;      // Shift day boundary vs server time (hours)

input group "R-multiple"
input ENUM_R_SOURCE InpRSource = R_FROM_SL; // How 1R is measured
input double InpFixedRisk      = 0;      // 1R in account currency (fixed mode, or fallback if no SL; 0 = none)

input group "Display"
input bool   InpStartInR         = false;  // Start in R mode (toggle on the dashboard)
input ENUM_THEME InpTheme        = THEME_LIGHT; // Colour theme (change it on the dashboard)
input bool   InpStartMinimized   = false;  // Start minimised (toggle on the dashboard)
input ENUM_MINI_POS InpMiniPos   = MINI_TOP; // Minimised strip position
input bool   InpShowStats        = true;   // Show stats cards (when there is room)
input bool   InpShowWeekly       = true;   // Show weekly total column
input bool   InpWeekStartsMonday = false;  // Week starts on Monday
input double InpScale            = 1.0;    // Extra UI scale
input bool   InpHidePriceChart   = true;   // Hide candles behind the dashboard
input string InpFont             = "Segoe UI";

//+------------------------------------------------------------------+
//| Theme                                                            |
//+------------------------------------------------------------------+
color P_PAGE, P_CARD, P_BORDER, P_TEXT, P_SUB, P_MUTED, P_FADED, P_GREEN, P_RED,
      P_WIN_BG, P_WIN_BD, P_LOSS_BG, P_LOSS_BD, P_BE_BG, P_WEEK_BG, P_ACCENT,
      P_SEG, P_TRACK, P_HOVER, P_SEL;
bool  g_dark = false;

#define N_THEMES 6
string THEME_NAMES[N_THEMES] = {"Light", "Dark", "Midnight", "Forest", "Paper", "Terminal"};
int    g_theme = 0;

color Mix(color a, color b, double t)
  {
   int ar = (int)(a & 0xFF), ag = (int)((a >> 8) & 0xFF), ab = (int)((a >> 16) & 0xFF);
   int br = (int)(b & 0xFF), bg = (int)((b >> 8) & 0xFF), bb = (int)((b >> 16) & 0xFF);
   int r  = (int)MathRound(ar + (br - ar) * t);
   int g  = (int)MathRound(ag + (bg - ag) * t);
   int bl = (int)MathRound(ab + (bb - ab) * t);
   return (color)(r | (g << 8) | (bl << 16));
  }

// builds a full palette from a few base colours
void Palette(color page, color card, color border, color text, color sub, color muted,
             color green, color red, color accent, bool dark)
  {
   g_dark = dark;
   P_PAGE = page;   P_CARD = card;   P_BORDER = border;
   P_TEXT = text;   P_SUB = sub;     P_MUTED = muted;
   P_FADED = Mix(card, muted, 0.45);
   P_GREEN = green; P_RED = red;     P_ACCENT = accent;
   P_WIN_BG  = Mix(card, green, dark ? 0.20 : 0.13);
   P_WIN_BD  = Mix(card, green, dark ? 0.34 : 0.26);
   P_LOSS_BG = Mix(card, red,   dark ? 0.20 : 0.12);
   P_LOSS_BD = Mix(card, red,   dark ? 0.34 : 0.24);
   P_BE_BG   = Mix(card, text,  dark ? 0.07 : 0.04);
   P_WEEK_BG = Mix(card, page,  0.5);
   P_SEG     = Mix(card, text,  dark ? 0.08 : 0.05);
   P_TRACK   = Mix(card, text,  dark ? 0.20 : 0.15);
   P_HOVER   = Mix(card, text,  dark ? 0.30 : 0.25);
   P_SEL     = Mix(card, accent, dark ? 0.22 : 0.12);
  }

// sets the palette only; the chart itself is updated by ApplyChartMode()
void ApplyTheme(int t)
  {
   g_theme = (int)MathMax(0, MathMin(N_THEMES - 1, t));
   switch(g_theme)
     {
      case THEME_DARK:
         g_dark = true;
         P_PAGE = C'14,14,17';     P_CARD = C'27,27,32';     P_BORDER = C'46,46,54';
         P_TEXT = C'236,237,241';  P_SUB = C'172,176,188';   P_MUTED = C'122,126,140';
         P_FADED = C'66,68,78';    P_GREEN = C'60,205,125';  P_RED = C'250,100,100';
         P_WIN_BG = C'17,50,33';   P_WIN_BD = C'27,78,50';
         P_LOSS_BG = C'60,23,27';  P_LOSS_BD = C'92,36,40';
         P_BE_BG = C'36,36,43';    P_WEEK_BG = C'22,22,27';  P_ACCENT = C'129,140,248';
         P_SEG = C'38,38,46';      P_TRACK = C'58,60,70';    P_HOVER = C'84,86,98';
         P_SEL = C'38,40,66';
         break;
      case THEME_MIDNIGHT:
         Palette(C'10,14,28', C'17,24,43', C'34,45,74', C'228,234,246', C'168,180,204', C'110,124,154',
                 C'52,211,153', C'251,113,133', C'56,189,248', true);
         break;
      case THEME_FOREST:
         Palette(C'12,22,16', C'20,35,26', C'38,60,46', C'230,240,232', C'170,194,178', C'116,144,126',
                 C'134,239,172', C'248,113,113', C'250,204,21', true);
         break;
      case THEME_PAPER:
         Palette(C'243,237,226', C'252,249,242', C'228,218,200', C'54,44,34', C'98,84,70', C'150,134,116',
                 C'58,128,72', C'186,66,52', C'176,112,48', false);
         break;
      case THEME_TERMINAL:
         Palette(C'0,0,0', C'13,13,13', C'42,42,42', C'232,232,232', C'170,170,170', C'115,115,115',
                 C'0,210,90', C'255,72,72', C'255,193,7', true);
         break;
      default:
         g_dark = false;
         P_PAGE = C'244,245,249';  P_CARD = C'255,255,255';  P_BORDER = C'228,230,236';
         P_TEXT = C'17,24,39';     P_SUB = C'75,85,99';      P_MUTED = C'136,143,158';
         P_FADED = C'205,209,217'; P_GREEN = C'22,150,72';   P_RED = C'220,45,45';
         P_WIN_BG = C'226,246,233'; P_WIN_BD = C'198,235,210';
         P_LOSS_BG = C'253,229,229'; P_LOSS_BD = C'248,204,204';
         P_BE_BG = C'241,242,246'; P_WEEK_BG = C'246,247,250'; P_ACCENT = C'99,102,241';
         P_SEG = C'241,242,246';   P_TRACK = C'215,219,226'; P_HOVER = C'190,195,206';
         P_SEL = C'236,238,255';
         break;
     }
  }

//+------------------------------------------------------------------+
//| Data                                                             |
//+------------------------------------------------------------------+
struct TradeRec
  {
   datetime          closeTime;   // server time of the closing deal
   datetime          dayKey;      // start of the (shifted) day it belongs to
   datetime          openTime;
   string            symbol;
   int               dir;         // 0 = buy, 1 = sell
   double            lots;
   double            gross;       // profit + swap
   double            fees;        // commission + fees (incl. share of entry commission)
   double            profit;      // net = gross + fees
   double            openPrice, closePrice, sl;
   double            risk;        // 1R in account currency (0 = unknown)
   double            r;           // profit / risk
   bool              hasR;
   int               digits;
   string            comment;
   string            entryCmt;    // comment of the opening deal (used to group strategies)
   long              magic;
   ulong             ticket;      // closing deal ticket
  };

struct HitBox { int key, x, y, w, h; };

#define PFX     "PCAL_"
#define K_PREV   1
#define K_NEXT   2
#define K_THIS   3
#define K_THEME  4
#define K_USD    5
#define K_R      6
#define K_CELL   100        // + cell index
#define M_CLOSE  1
#define M_PREV   2
#define M_NEXT   3
#define M_BODY   4
#define M_TRACK  5
#define M_ROWS   6
#define M_HDR    10         // + column index (sortable headers)
#define M_ROW    1000       // + trade index within the list
#define M_BACK   7
#define R_ROWS   8
#define R_SCOPE  20         // + 0 month on screen, 1 all time
#define R_GRP    22         // + 0 magic + comment, 1 magic, 2 comment
#define R_HDR    30         // + ranking column
#define R_ROW    1000000    // + position in the ranking
#define K_RANK   7
#define K_MINI   8
#define K_MENU   9          // theme menu background (swallows clicks)
#define K_TITEM  200        // + theme index in the theme menu
#define V_DAY    1
#define V_RANK   2
#define V_GROUP  3

TradeRec g_trades[];
int      g_year, g_month;
bool     g_unitR = false;
double   g_scale = 1.0;
string   g_cur = "$";
bool     g_dirty = false;
datetime g_lastToday = 0;
long     g_prevShow = 1, g_prevFg = 0, g_prevScroll = 1, g_prevBg = 0, g_prevMove = 0;

CCanvas  g_cv;                    // calendar
CCanvas  g_mv;                    // day modal (overlay)
bool     g_mvOn = false;
int      g_W = 0, g_H = 0;

HitBox   g_hits[], g_mhits[];
int      g_hover = -1, g_mHover = -1;
datetime cellDate[42];
int      cellTrades[42];

datetime g_modalDay = 0;
int      g_off = 0, g_vis = 1, g_dayN = 0;
ulong    g_selTicket = 0;
int      g_sortCol = 0;          // 0 Time, 1 Symbol, 2 Type, 3 Lots, 4 Profit, 5 R, 6 Comment
bool     g_sortDesc = false;
int      g_view = 0;               // V_DAY / V_RANK / V_GROUP while the overlay is open
string   g_groupKey = "";
bool     g_rankAll = false;        // ranking period: false = month on screen, true = all time
int      g_groupBy = 0;            // 0 magic + comment, 1 magic, 2 comment
int      g_rSortCol = 6;           // 1 Strategy, 2 Trades, 3 Win %, 4 PF, 5 Avg, 6 Net
bool     g_rSortDesc = true;
int      g_rOff = 0, g_rVis = 1;
bool     g_mini = false;           // dashboard minimised to a one-week strip
bool     g_menuOpen = false;       // theme menu open
datetime g_miniStart = 0;          // first day of the week shown when minimised
int      g_cvW = 0, g_cvH = 0;     // current size of the calendar canvas
int      g_themeBtnX = 0, g_themeBtnY = 0;   // bottom-right corner of the theme button
int      g_cvY = 0;                // chart y of the calendar canvas (non-zero when the strip sits at the bottom)
bool     g_menuUp = false;         // theme menu opens above the button
int      g_trackY = 0, g_thumbY = 0, g_thumbH = 0;

string MONTHS[12] = {"January","February","March","April","May","June","July",
                     "August","September","October","November","December"};
string WDAYS[7]   = {"Sun","Mon","Tue","Wed","Thu","Fri","Sat"};

//+------------------------------------------------------------------+
//| Small helpers                                                    |
//+------------------------------------------------------------------+
int      S(double v)          { return (int)MathRound(v * g_scale); }
uint     A(color c, uchar a = 255) { return ColorToARGB(c, a); }
datetime DayStart(datetime t) { return (datetime)((long)t - ((long)t % 86400)); }
datetime TodayKey()           { return DayStart(TimeCurrent() + InpDayShiftHours * 3600); }
string   TwoDigits(int v)     { return (v < 10 ? "0" : "") + IntegerToString(v); }
double   Clamp01(double v)    { return v < 0 ? 0 : (v > 1 ? 1 : v); }
string   GvKey(string what)   { return PFX + what + "_" + IntegerToString(ChartID()); }

void AddHit(HitBox &arr[], int key, int x, int y, int w, int h)
  {
   int n = ArraySize(arr);
   ArrayResize(arr, n + 1, 64);
   arr[n].key = key; arr[n].x = x; arr[n].y = y; arr[n].w = w; arr[n].h = h;
  }

int HitTest(HitBox &arr[], int x, int y)
  {
   for(int i = ArraySize(arr) - 1; i >= 0; i--)
      if(x >= arr[i].x && x < arr[i].x + arr[i].w && y >= arr[i].y && y < arr[i].y + arr[i].h)
         return arr[i].key;
   return -1;
  }

string Money(double v, bool withSign = true)
  {
   if(MathAbs(v) < 0.005)
      v = 0.0;
   string s   = DoubleToString(MathAbs(v), 2);
   int    dot = StringFind(s, ".");
   string ip  = StringSubstr(s, 0, dot), fp = StringSubstr(s, dot);
   string out = "";
   int n = StringLen(ip);
   for(int i = 0; i < n; i++)
     {
      out += StringSubstr(ip, i, 1);
      int rem = n - 1 - i;
      if(rem > 0 && rem % 3 == 0)
         out += ",";
     }
   string pre = (v < 0) ? "-" : ((withSign && v > 0) ? "+" : "");
   return pre + g_cur + out + fp;
  }

string RStr(double v, bool withSign = true)
  {
   if(MathAbs(v) < 0.005)
      v = 0.0;
   string pre = (v < 0) ? "-" : ((withSign && v > 0) ? "+" : "");
   return pre + DoubleToString(MathAbs(v), 2) + "R";
  }

string Fmt(double v, bool withSign = true) { return g_unitR ? RStr(v, withSign) : Money(v, withSign); }

color  PnlColor(double v) { return (v > 0.0049) ? P_GREEN : ((v < -0.0049) ? P_RED : P_TEXT); }

// value of a trade in the active unit
double Val(const TradeRec &t) { return g_unitR ? (t.hasR ? t.r : 0.0) : t.profit; }

string CurrencySymbol(string c)
  {
   if(c == "USD" || c == "AUD" || c == "CAD" || c == "NZD" || c == "SGD" || c == "HKD")
      return "$";
   if(c == "EUR") return "€";
   if(c == "GBP") return "£";
   if(c == "JPY") return "¥";
   return c + " ";
  }

//+------------------------------------------------------------------+
//| Drawing primitives (anti-aliased)                                |
//+------------------------------------------------------------------+
void Blend(CCanvas &cv, int x, int y, uint src, double cov)
  {
   if(cov <= 0 || x < 0 || y < 0 || x >= cv.Width() || y >= cv.Height())
      return;
   double sa = ((src >> 24) & 0xFF) / 255.0 * MathMin(cov, 1.0);
   if(sa <= 0)
      return;
   uint   dst = cv.PixelGet(x, y);
   double da  = ((dst >> 24) & 0xFF) / 255.0;
   double oa  = sa + da * (1.0 - sa);
   if(oa <= 0)
      return;
   uint r = (uint)MathRound((((src >> 16) & 0xFF) * sa + ((dst >> 16) & 0xFF) * da * (1 - sa)) / oa);
   uint g = (uint)MathRound((((src >> 8) & 0xFF) * sa + ((dst >> 8) & 0xFF) * da * (1 - sa)) / oa);
   uint b = (uint)MathRound(((src & 0xFF) * sa + (dst & 0xFF) * da * (1 - sa)) / oa);
   cv.PixelSet(x, y, ((uint)MathRound(oa * 255) << 24) | (r << 16) | (g << 8) | b);
  }

void RectFill(CCanvas &cv, int x1, int y1, int x2, int y2, uint clr)
  {
   if(x2 < x1 || y2 < y1)
      return;
   if((clr >> 24) == 255)
     {
      cv.FillRectangle(x1, y1, x2, y2, clr);
      return;
     }
   for(int y = y1; y <= y2; y++)
      for(int x = x1; x <= x2; x++)
         Blend(cv, x, y, clr, 1.0);
  }

void FillRR(CCanvas &cv, int x, int y, int w, int h, int r, uint clr)
  {
   if(w <= 0 || h <= 0)
      return;
   r = MathMax(0, MathMin(r, MathMin(w, h) / 2));
   RectFill(cv, x + r, y, x + w - r - 1, y + h - 1, clr);
   RectFill(cv, x, y + r, x + r - 1, y + h - r - 1, clr);
   RectFill(cv, x + w - r, y + r, x + w - 1, y + h - r - 1, clr);
   for(int j = 0; j < r; j++)
      for(int i = 0; i < r; i++)
        {
         double dx = r - (i + 0.5), dy = r - (j + 0.5);
         double cov = Clamp01(r - MathSqrt(dx * dx + dy * dy) + 0.5);
         if(cov <= 0)
            continue;
         Blend(cv, x + i, y + j, clr, cov);
         Blend(cv, x + w - 1 - i, y + j, clr, cov);
         Blend(cv, x + i, y + h - 1 - j, clr, cov);
         Blend(cv, x + w - 1 - i, y + h - 1 - j, clr, cov);
        }
  }

void Card(CCanvas &cv, int x, int y, int w, int h, int r, color fill, color border, int bw = 1)
  {
   FillRR(cv, x, y, w, h, r, A(border));
   FillRR(cv, x + bw, y + bw, w - 2 * bw, h - 2 * bw, r - bw, A(fill));
  }

// ring segment; t measured clockwise from 12 o'clock, radians
void Arc(CCanvas &cv, double cx, double cy, double ro, double ri, double t0, double t1, uint clr)
  {
   double span = t1 - t0;
   if(span <= 0)
      return;
   bool full = (span >= 2 * M_PI - 1e-6);
   int xa = (int)MathFloor(cx - ro - 1), xb = (int)MathCeil(cx + ro + 1);
   int ya = (int)MathFloor(cy - ro - 1), yb = (int)MathCeil(cy + ro + 1);
   for(int y = ya; y <= yb; y++)
      for(int x = xa; x <= xb; x++)
        {
         double dx = x + 0.5 - cx, dy = y + 0.5 - cy;
         double d  = MathSqrt(dx * dx + dy * dy);
         double cov = Clamp01(ro - d + 0.5) * Clamp01(d - ri + 0.5);
         if(cov <= 0)
            continue;
         if(!full)
           {
            double t = MathArctan2(dx, -dy);
            if(t < 0) t += 2 * M_PI;
            double u = MathMod(t - t0 + 4 * M_PI, 2 * M_PI);
            if(u <= span)
               cov *= Clamp01(MathMin(u, span - u) * d + 0.5);
            else
               cov *= Clamp01(0.5 - MathMin(u - span, 2 * M_PI - u) * d);
            if(cov <= 0)
               continue;
           }
         Blend(cv, x, y, clr, cov);
        }
  }

void Disc(CCanvas &cv, double cx, double cy, double r, uint clr) { Arc(cv, cx, cy, r, -1, 0, 2 * M_PI, clr); }

void Line(CCanvas &cv, int x1, int y1, int x2, int y2, color c, int size)
  {
   cv.LineThick(x1, y1, x2, y2, A(c), MathMax(size, 1), STYLE_SOLID, LINE_END_ROUND);
  }

void Chevron(CCanvas &cv, int cx, int cy, int dir, color c)
  {
   int s = S(5), t = MathMax(S(2), 2);
   if(dir < 0)
     {
      Line(cv, cx + s / 2, cy - s, cx - s / 2, cy, c, t);
      Line(cv, cx - s / 2, cy, cx + s / 2, cy + s, c, t);
     }
   else
     {
      Line(cv, cx - s / 2, cy - s, cx + s / 2, cy, c, t);
      Line(cv, cx + s / 2, cy, cx - s / 2, cy + s, c, t);
     }
  }

void Font(CCanvas &cv, double pt, int weight)
  {
   cv.FontSet(InpFont, -(int)MathRound(pt * 10 * InpScale), weight);
  }

void T(CCanvas &cv, int x, int y, string s, double pt, color c,
       uint align = TA_LEFT | TA_TOP, int weight = FW_NORMAL)
  {
   Font(cv, pt, weight);
   cv.TextOut(x, y, s, A(c), align);
  }

int TW(CCanvas &cv, string s, double pt, int weight = FW_NORMAL)
  {
   Font(cv, pt, weight);
   return cv.TextWidth(s);
  }

string Fit(CCanvas &cv, string s, int maxW, double pt, int weight = FW_NORMAL)
  {
   Font(cv, pt, weight);
   if(cv.TextWidth(s) <= maxW)
      return s;
   while(StringLen(s) > 1)
     {
      s = StringSubstr(s, 0, StringLen(s) - 1);
      if(cv.TextWidth(s + "…") <= maxW)
         return s + "…";
     }
   return s;
  }

// word-wrap into at most maxLines lines; last line gets an ellipsis if cut
int Wrap(CCanvas &cv, string s, int maxW, double pt, string &lines[], int maxLines)
  {
   ArrayResize(lines, 0);
   Font(cv, pt, FW_NORMAL);
   string words[];
   int nw = StringSplit(s, ' ', words);
   string cur = "";
   int i = 0;
   for(; i < nw; i++)
     {
      string trial = (cur == "") ? words[i] : cur + " " + words[i];
      if(cv.TextWidth(trial) <= maxW || cur == "")
        {
         cur = trial;
         continue;
        }
      int n = ArraySize(lines);
      ArrayResize(lines, n + 1);
      lines[n] = cur;
      cur = words[i];
      if(n + 1 >= maxLines)
         break;
     }
   if(ArraySize(lines) < maxLines && cur != "")
     {
      int n = ArraySize(lines);
      ArrayResize(lines, n + 1);
      lines[n] = cur;
      cur = "";
      i = nw;
     }
   int n = ArraySize(lines);
   for(int k = 0; k < n; k++)
      if(cv.TextWidth(lines[k]) > maxW || (k == n - 1 && i < nw))
         lines[k] = Fit(cv, lines[k] + ((k == n - 1 && i < nw) ? " …" : ""), maxW, pt);
   return n;
  }

void Btn(CCanvas &cv, int x, int y, int w, int h, bool hov)
  {
   Card(cv, x, y, w, h, S(9), hov ? P_SEG : P_CARD, hov ? P_HOVER : P_BORDER);
  }

//+------------------------------------------------------------------+
//| History                                                          |
//+------------------------------------------------------------------+
double RiskMoney(string sym, int dir, double lots, double openPrice, double sl)
  {
   if(sl <= 0 || lots <= 0)
      return 0;
   double pr = 0;
   if(!OrderCalcProfit(dir == 0 ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, sym, lots, openPrice, sl, pr))
      return 0;
   return (pr < 0) ? -pr : 0;
  }

void LoadHistory()
  {
   ArrayResize(g_trades, 0, 1024);
   if(!HistorySelect(0, TimeCurrent() + 2 * 86400))
      return;

   CHashMap<ulong, int> entryIdx;      // position id -> index of its entry deal
   int total = HistoryDealsTotal();
   ulong tickets[];
   ArrayResize(tickets, total);
   for(int i = 0; i < total; i++)
      tickets[i] = HistoryDealGetTicket(i);

   for(int i = 0; i < total; i++)
     {
      ulong t = tickets[i];
      if(t == 0)
         continue;
      long type = HistoryDealGetInteger(t, DEAL_TYPE);
      if(type != DEAL_TYPE_BUY && type != DEAL_TYPE_SELL)
         continue;
      if(HistoryDealGetInteger(t, DEAL_ENTRY) == DEAL_ENTRY_IN)
        {
         ulong pos = (ulong)HistoryDealGetInteger(t, DEAL_POSITION_ID);
         int dummy;
         if(!entryIdx.TryGetValue(pos, dummy))
            entryIdx.Add(pos, i);
        }
     }

   for(int i = 0; i < total; i++)
     {
      ulong t = tickets[i];
      if(t == 0)
         continue;
      long type = HistoryDealGetInteger(t, DEAL_TYPE);
      if(type != DEAL_TYPE_BUY && type != DEAL_TYPE_SELL)
         continue;
      long entry = HistoryDealGetInteger(t, DEAL_ENTRY);
      if(entry != DEAL_ENTRY_OUT && entry != DEAL_ENTRY_OUT_BY && entry != DEAL_ENTRY_INOUT)
         continue;

      TradeRec r;
      r.ticket     = t;
      r.closeTime  = (datetime)HistoryDealGetInteger(t, DEAL_TIME);
      r.symbol     = HistoryDealGetString(t, DEAL_SYMBOL);
      r.lots       = HistoryDealGetDouble(t, DEAL_VOLUME);
      r.magic      = HistoryDealGetInteger(t, DEAL_MAGIC);
      r.dir        = (type == DEAL_TYPE_SELL) ? 0 : 1;   // closing sell => it was a buy
      r.openTime   = 0;
      r.openPrice  = 0;
      r.closePrice = HistoryDealGetDouble(t, DEAL_PRICE);
      r.sl         = 0;
      r.gross      = HistoryDealGetDouble(t, DEAL_PROFIT) + HistoryDealGetDouble(t, DEAL_SWAP);
      r.fees       = HistoryDealGetDouble(t, DEAL_COMMISSION) + HistoryDealGetDouble(t, DEAL_FEE);
      string exitCmt  = HistoryDealGetString(t, DEAL_COMMENT);
      string entryCmt = "";
      double entryShare = 1.0;

      ulong pos = (ulong)HistoryDealGetInteger(t, DEAL_POSITION_ID);
      int ei;
      if(entryIdx.TryGetValue(pos, ei))
        {
         ulong et = tickets[ei];
         r.dir       = (HistoryDealGetInteger(et, DEAL_TYPE) == DEAL_TYPE_BUY) ? 0 : 1;
         r.openTime  = (datetime)HistoryDealGetInteger(et, DEAL_TIME);
         r.openPrice = HistoryDealGetDouble(et, DEAL_PRICE);
         r.magic     = HistoryDealGetInteger(et, DEAL_MAGIC);
         entryCmt    = HistoryDealGetString(et, DEAL_COMMENT);
         double evol = HistoryDealGetDouble(et, DEAL_VOLUME);
         if(evol > 0)
            entryShare = MathMin(r.lots / evol, 1.0);
         r.fees += (HistoryDealGetDouble(et, DEAL_COMMISSION) + HistoryDealGetDouble(et, DEAL_FEE)) * entryShare;
         // stop loss at entry: from the entry deal, else from the opening order
         r.sl = HistoryDealGetDouble(et, DEAL_SL);
         if(r.sl <= 0)
           {
            ulong ord = (ulong)HistoryDealGetInteger(et, DEAL_ORDER);
            if(ord > 0)
               r.sl = HistoryOrderGetDouble(ord, ORDER_SL);
           }
        }

      if(InpMagic >= 0 && r.magic != InpMagic)
         continue;
      if(InpSymbol != "" && r.symbol != InpSymbol)
         continue;

      r.profit = r.gross + r.fees;
      r.digits = (int)SymbolInfoInteger(r.symbol, SYMBOL_DIGITS);
      if(r.digits <= 0 && r.closePrice > 0)
         r.digits = 5;

      // 1R
      r.risk = 0;
      if(InpRSource == R_FROM_SL && r.openPrice > 0)
         r.risk = RiskMoney(r.symbol, r.dir, r.lots, r.openPrice, r.sl);
      if(r.risk <= 0 && InpFixedRisk > 0)
         r.risk = InpFixedRisk * entryShare;
      r.hasR = (r.risk > 0);
      r.r    = r.hasR ? r.profit / r.risk : 0;

      StringTrimLeft(entryCmt); StringTrimRight(entryCmt);
      StringTrimLeft(exitCmt);  StringTrimRight(exitCmt);
      r.entryCmt = entryCmt;
      if(entryCmt != "" && exitCmt != "" && entryCmt != exitCmt)
         r.comment = entryCmt + " | " + exitCmt;
      else
         r.comment = (entryCmt != "") ? entryCmt : exitCmt;

      r.dayKey = DayStart(r.closeTime + InpDayShiftHours * 3600);

      int n = ArraySize(g_trades);
      ArrayResize(g_trades, n + 1, 1024);
      g_trades[n] = r;
     }
  }

//+------------------------------------------------------------------+
//| Month statistics                                                 |
//+------------------------------------------------------------------+
struct MonthStats
  {
   int               n, wins, losses, be;
   double            net, gross, fees;            // money
   double            netV;                        // active unit
   double            winV, lossV;                 // sums of positive / negative unit values
   int               nWinV, nLossV;
   double            rSum;
   int               rN, noR;
   int               days, gDays, rDays, bDays;
  };

void CalcMonth(MonthStats &m)
  {
   ZeroMemory(m);
   double dayP[32];
   int    dayC[32];
   ArrayInitialize(dayP, 0);
   ArrayInitialize(dayC, 0);
   int nT = ArraySize(g_trades);
   for(int i = 0; i < nT; i++)
     {
      MqlDateTime td;
      TimeToStruct(g_trades[i].dayKey, td);
      if(td.year != g_year || td.mon != g_month)
         continue;
      double p = g_trades[i].profit, v = Val(g_trades[i]);
      m.n++;
      if(p > 0) m.wins++; else if(p < 0) m.losses++; else m.be++;
      m.net += p; m.gross += g_trades[i].gross; m.fees += g_trades[i].fees;
      m.netV += v;
      if(v > 0) { m.winV += v; m.nWinV++; }
      else if(v < 0) { m.lossV += v; m.nLossV++; }
      if(g_trades[i].hasR) { m.rSum += g_trades[i].r; m.rN++; } else m.noR++;
      dayP[td.day] += v;            // day result in the active unit ($ or R)
      dayC[td.day]++;
     }
   for(int d = 1; d <= 31; d++)
     {
      if(dayC[d] == 0)
         continue;
      m.days++;
      if(dayP[d] > 0.0049) m.gDays++;
      else if(dayP[d] < -0.0049) m.rDays++;
      else m.bDays++;
     }
  }

//+------------------------------------------------------------------+
//| Stats cards (ref 4)                                              |
//+------------------------------------------------------------------+
void Gauge(CCanvas &cv, int cx, int cy, int ro, int th, int w, int b, int l)
  {
   double t0 = 1.5 * M_PI;            // 9 o'clock
   int tot = w + b + l;
   if(tot <= 0)
      Arc(cv, cx, cy, ro, ro - th, t0, t0 + M_PI, A(P_TRACK));
   else
     {
      int nseg = (w > 0) + (b > 0) + (l > 0);
      double gap = 0.06, avail = M_PI - gap * (nseg - 1), t = t0;
      int    vals[3];
      color  cols[3];
      vals[0] = w; vals[1] = b; vals[2] = l;
      cols[0] = P_GREEN; cols[1] = P_TRACK; cols[2] = P_RED;
      for(int k = 0; k < 3; k++)
        {
         if(vals[k] <= 0)
            continue;
         double span = avail * vals[k] / tot;
         Arc(cv, cx, cy, ro, ro - th, t, t + span, A(cols[k]));
         t += span + gap;
        }
     }
   int ly = cy + S(14);
   T(cv, cx - ro + th / 2, ly, IntegerToString(w), 10, P_GREEN, TA_CENTER | TA_VCENTER, FW_SEMIBOLD);
   T(cv, cx, ly, IntegerToString(b), 10, P_MUTED, TA_CENTER | TA_VCENTER, FW_SEMIBOLD);
   T(cv, cx + ro - th / 2, ly, IntegerToString(l), 10, P_RED, TA_CENTER | TA_VCENTER, FW_SEMIBOLD);
  }

void Donut(CCanvas &cv, int cx, int cy, int ro, int th, double win, double loss)
  {
   double tot = win + loss;
   if(tot <= 0)
     {
      Arc(cv, cx, cy, ro, ro - th, 0, 2 * M_PI, A(P_TRACK));
      return;
     }
   double fw = win / tot;
   if(fw >= 0.999) { Arc(cv, cx, cy, ro, ro - th, 0, 2 * M_PI, A(P_GREEN)); return; }
   if(fw <= 0.001) { Arc(cv, cx, cy, ro, ro - th, 0, 2 * M_PI, A(P_RED));   return; }
   double gap = 0.08;
   Arc(cv, cx, cy, ro, ro - th, gap / 2, 2 * M_PI * fw - gap / 2, A(P_GREEN));
   Arc(cv, cx, cy, ro, ro - th, 2 * M_PI * fw + gap / 2, 2 * M_PI - gap / 2, A(P_RED));
  }

void StatsRow(CCanvas &cv, int x, int y, int w, int h, const MonthStats &m)
  {
   int gap = S(14);
   int cw = (w - gap * 4) / 5;
   bool gfx = (cw >= S(230));
   int vy = y + S(60);          // value line (v-centre)
   int sy = y + S(86);          // sub line

   //--- 1. Net P&L
   int cx = x;
   Card(cv, cx, y, cw, h, S(14), P_CARD, P_BORDER);
   T(cv, cx + S(20), y + S(26), "Net P&L", 10, P_SUB, TA_LEFT | TA_VCENTER, FW_SEMIBOLD);
   int tw = TW(cv, "Net P&L", 10, FW_SEMIBOLD);
   string nb = IntegerToString(m.n);
   int bw = TW(cv, nb, 8.5, FW_SEMIBOLD) + S(14);
   FillRR(cv, cx + S(28) + tw, y + S(26) - S(10), bw, S(20), S(10), A(P_SEG));
   T(cv, cx + S(28) + tw + bw / 2, y + S(26), nb, 8.5, P_SUB, TA_CENTER | TA_VCENTER, FW_SEMIBOLD);
   T(cv, cx + S(20), vy, Fit(cv, Fmt(m.netV, false), cw - S(40), 19, FW_BOLD), 19, PnlColor(m.netV), TA_LEFT | TA_VCENTER, FW_BOLD);
   string sub = g_unitR ? "Net " + Money(m.net) + (m.noR > 0 ? " · " + IntegerToString(m.noR) + " w/o SL" : "")
                : "Gross " + Money(m.gross, false) + " · Fees " + Money(-m.fees, false);
   T(cv, cx + S(20), sy, Fit(cv, sub, cw - S(36), 9), 9, P_MUTED, TA_LEFT | TA_VCENTER);

   //--- 2. Trade win %
   cx += cw + gap;
   Card(cv, cx, y, cw, h, S(14), P_CARD, P_BORDER);
   T(cv, cx + S(20), y + S(26), "Trade win %", 10, P_SUB, TA_LEFT | TA_VCENTER, FW_SEMIBOLD);
   string wr = (m.n > 0) ? DoubleToString(100.0 * m.wins / m.n, 1) + "%" : "—";
   T(cv, cx + S(20), vy, wr, 19, P_TEXT, TA_LEFT | TA_VCENTER, FW_BOLD);
   double expV = g_unitR ? (m.rN > 0 ? m.rSum / m.rN : 0) : (m.n > 0 ? m.net / m.n : 0);
   T(cv, cx + S(20), sy, "Expectancy " + Fmt(expV), 9, P_MUTED, TA_LEFT | TA_VCENTER);
   if(gfx)
      Gauge(cv, cx + cw - S(70), y + S(66), S(46), S(10), m.wins, m.be, m.losses);

   //--- 3. Profit factor
   cx += cw + gap;
   Card(cv, cx, y, cw, h, S(14), P_CARD, P_BORDER);
   T(cv, cx + S(20), y + S(26), "Profit factor", 10, P_SUB, TA_LEFT | TA_VCENTER, FW_SEMIBOLD);
   string pf = (m.lossV < 0) ? DoubleToString(m.winV / -m.lossV, 2) : (m.winV > 0 ? "∞" : "—");
   T(cv, cx + S(20), vy, pf, 19, P_TEXT, TA_LEFT | TA_VCENTER, FW_BOLD);
   T(cv, cx + S(20), sy, "Avg " + (m.rN > 0 ? RStr(m.rSum / m.rN) : "—R"), 9, P_MUTED, TA_LEFT | TA_VCENTER);
   if(gfx)
      Donut(cv, cx + cw - S(56), y + h / 2, S(30), S(10), m.winV, -m.lossV);

   //--- 4. Day win %
   cx += cw + gap;
   Card(cv, cx, y, cw, h, S(14), P_CARD, P_BORDER);
   T(cv, cx + S(20), y + S(26), "Day win %", 10, P_SUB, TA_LEFT | TA_VCENTER, FW_SEMIBOLD);
   string dw = (m.days > 0) ? DoubleToString(100.0 * m.gDays / m.days, 1) + "%" : "—";
   T(cv, cx + S(20), vy, dw, 19, P_TEXT, TA_LEFT | TA_VCENTER, FW_BOLD);
   T(cv, cx + S(20), sy, IntegerToString(m.days) + " trading day" + (m.days == 1 ? "" : "s"), 9, P_MUTED, TA_LEFT | TA_VCENTER);
   if(gfx)
      Gauge(cv, cx + cw - S(70), y + S(66), S(46), S(10), m.gDays, m.bDays, m.rDays);

   //--- 5. Avg win / avg loss
   cx += cw + gap;
   int lw = x + w - cx;
   Card(cv, cx, y, lw, h, S(14), P_CARD, P_BORDER);
   T(cv, cx + S(20), y + S(26), "Avg win / loss", 10, P_SUB, TA_LEFT | TA_VCENTER, FW_SEMIBOLD);
   double aw = (m.nWinV > 0) ? m.winV / m.nWinV : 0;
   double al = (m.nLossV > 0) ? -m.lossV / m.nLossV : 0;
   string ratio = (al > 0) ? DoubleToString(aw / al, 2) : (aw > 0 ? "∞" : "—");
   T(cv, cx + S(20), vy, ratio, 19, P_TEXT, TA_LEFT | TA_VCENTER, FW_BOLD);
   if(gfx)
     {
      int bwid = S(130), bx = cx + lw - S(20) - bwid, by = y + S(50), bh = S(8);
      double tot = aw + al;
      int gw = (tot > 0) ? (int)(bwid * aw / tot) : bwid / 2;
      int gp = S(4);
      if(tot <= 0)
         FillRR(cv, bx, by, bwid, bh, bh / 2, A(P_TRACK));
      else
        {
         if(gw > gp) FillRR(cv, bx, by, gw - gp / 2, bh, bh / 2, A(P_GREEN));
         if(bwid - gw > gp) FillRR(cv, bx + gw + gp / 2, by, bwid - gw - gp / 2, bh, bh / 2, A(P_RED));
        }
      T(cv, bx, by + S(22), Fmt(aw, false), 9, P_GREEN, TA_LEFT | TA_VCENTER, FW_SEMIBOLD);
      T(cv, bx + bwid, by + S(22), Fmt(-al), 9, P_RED, TA_RIGHT | TA_VCENTER, FW_SEMIBOLD);
     }
   else
      T(cv, cx + S(20), sy, Fmt(aw, false) + " / " + Fmt(-al), 9, P_MUTED, TA_LEFT | TA_VCENTER);
  }

//+------------------------------------------------------------------+
//| Calendar (ref 3)                                                 |
//+------------------------------------------------------------------+
void ThemeIcon(CCanvas &cv, int cx, int cy)
  {   // monochrome "contrast" glyph: a ring with its left half filled
   double ro = MathMax(S(7.5), 6.0), w = MathMax(S(1.6), 1.6);
   Arc(cv, cx, cy, ro, ro - w, 0, 2 * M_PI, A(P_TEXT));
   Arc(cv, cx, cy, ro, -1, M_PI, 2 * M_PI, A(P_TEXT));
  }

void MinIcon(CCanvas &cv, int cx, int cy, bool expand)
  {
   int t = MathMax(S(1.6), 2);
   if(!expand)
     {   // minimise: a bar
      Line(cv, cx - S(6), cy + S(4), cx + S(6), cy + S(4), P_TEXT, t);
      return;
     }
   // expand: a window outline
   int s = S(6);
   Line(cv, cx - s, cy - s, cx + s, cy - s, P_TEXT, t);
   Line(cv, cx + s, cy - s, cx + s, cy + s, P_TEXT, t);
   Line(cv, cx + s, cy + s, cx - s, cy + s, P_TEXT, t);
   Line(cv, cx - s, cy + s, cx - s, cy - s, P_TEXT, t);
  }

void UnitToggle(int rx, int hy, int segW, int bh)
  {
   Card(g_cv, rx, hy, segW, bh, S(10), P_SEG, P_BORDER);
   int half = (segW - S(8)) / 2;
   int ax = g_unitR ? rx + S(4) + half : rx + S(4);
   Card(g_cv, ax, hy + S(4), half, bh - S(8), S(7), P_CARD, P_BORDER);
   string curLbl = g_cur;
   StringTrimRight(curLbl);
   T(g_cv, rx + S(4) + half / 2, hy + bh / 2, curLbl, 10.5, !g_unitR ? P_TEXT : (g_hover == K_USD ? P_SUB : P_MUTED), TA_CENTER | TA_VCENTER, FW_BOLD);
   T(g_cv, rx + S(4) + half + half / 2, hy + bh / 2, "R", 10.5, g_unitR ? P_TEXT : (g_hover == K_R ? P_SUB : P_MUTED), TA_CENTER | TA_VCENTER, FW_BOLD);
   AddHit(g_hits, K_USD, rx, hy, segW / 2, bh);
   AddHit(g_hits, K_R, rx + segW / 2, hy, segW - segW / 2, bh);
  }

int MenuHeight() { return N_THEMES * S(38) + S(12); }

void ThemeMenu()
  {
   int mw = S(220), rowH = S(38), mh = MenuHeight();
   int x = MathMax(S(6), g_themeBtnX - mw), y = g_themeBtnY + S(6);
   if(g_menuUp)
      y = g_themeBtnY - S(32) - S(6) - mh;   // above the button (button height S(32))

   // preview colours of every theme, then restore the active one
   color sp[N_THEMES], sb[N_THEMES], sg[N_THEMES], sr[N_THEMES], sa[N_THEMES];
   int cur = g_theme;
   for(int i = 0; i < N_THEMES; i++)
     {
      ApplyTheme(i);
      sp[i] = P_PAGE; sb[i] = P_BORDER; sg[i] = P_GREEN; sr[i] = P_RED; sa[i] = P_ACCENT;
     }
   ApplyTheme(cur);

   FillRR(g_cv, x - S(2), y + S(2), mw + S(4), mh + S(4), S(14), A(clrBlack, 35));
   Card(g_cv, x, y, mw, mh, S(12), P_CARD, P_BORDER);
   AddHit(g_hits, K_MENU, x, y, mw, mh);
   for(int i = 0; i < N_THEMES; i++)
     {
      int ry = y + S(6) + i * rowH, my = ry + rowH / 2;
      if(g_hover == K_TITEM + i)
         FillRR(g_cv, x + S(6), ry, mw - S(12), rowH, S(8), A(P_SEG));
      int swx = x + S(16), swy = ry + S(8), sww = S(42), swh = rowH - S(16);
      Card(g_cv, swx, swy, sww, swh, S(6), sp[i], sb[i]);
      Disc(g_cv, swx + S(11), swy + swh / 2.0, S(4), A(sg[i]));
      Disc(g_cv, swx + S(21), swy + swh / 2.0, S(4), A(sa[i]));
      Disc(g_cv, swx + S(31), swy + swh / 2.0, S(4), A(sr[i]));
      T(g_cv, swx + sww + S(14), my, THEME_NAMES[i], 10, P_TEXT, TA_LEFT | TA_VCENTER, i == g_theme ? FW_BOLD : FW_NORMAL);
      if(i == g_theme)
        {
         int ck = x + mw - S(26);
         Line(g_cv, ck - S(5), my, ck - S(1), my + S(4), P_ACCENT, MathMax(S(2), 2));
         Line(g_cv, ck - S(1), my + S(4), ck + S(7), my - S(5), P_ACCENT, MathMax(S(2), 2));
        }
      AddHit(g_hits, K_TITEM + i, x, ry, mw, rowH);
     }
  }

void EnsureCanvasSize(int w, int h)
  {
   w = MathMax(w, 1);
   h = MathMax(h, 1);
   if(w == g_cvW && h == g_cvH)
      return;
   g_cv.Resize(w, h);
   ObjectSetInteger(0, PFX + "cv", OBJPROP_XSIZE, w);
   ObjectSetInteger(0, PFX + "cv", OBJPROP_YSIZE, h);
   g_cvW = w;
   g_cvH = h;
  }

void SetCanvasY(int y)
  {
   if(y == g_cvY)
      return;
   ObjectSetInteger(0, PFX + "cv", OBJPROP_YDISTANCE, y);
   g_cvY = y;
  }

datetime WeekStartOf(datetime d)
  {
   MqlDateTime t;
   TimeToStruct(d, t);
   int off = InpWeekStartsMonday ? (t.day_of_week + 6) % 7 : t.day_of_week;
   return DayStart(d) - off * 86400;
  }

string Month3(int m) { return StringSubstr(MONTHS[m - 1], 0, 3); }

string WeekLabel(datetime ws)
  {
   MqlDateTime a, b;
   TimeToStruct(ws, a);
   TimeToStruct(ws + 6 * 86400, b);
   if(a.mon == b.mon)
      return Month3(a.mon) + " " + IntegerToString(a.day) + " – " + IntegerToString(b.day) + ", " + IntegerToString(b.year);
   if(a.year == b.year)
      return Month3(a.mon) + " " + IntegerToString(a.day) + " – " + Month3(b.mon) + " " + IntegerToString(b.day) + ", " + IntegerToString(b.year);
   return Month3(a.mon) + " " + IntegerToString(a.day) + ", " + IntegerToString(a.year) + " – " +
          Month3(b.mon) + " " + IntegerToString(b.day) + ", " + IntegerToString(b.year);
  }

void RankIcon(CCanvas &cv, int cx, int cy, color c)
  {   // podium: 2nd, 1st, 3rd
   int w = MathMax(S(4.5), 4), g = MathMax(S(1.5), 1), base = cy + S(7);
   FillRR(cv, cx - w / 2 - g - w, base - S(9), w, S(9), MathMax(S(1), 1), A(c));
   FillRR(cv, cx - w / 2, base - S(14), w, S(14), MathMax(S(1), 1), A(c));
   FillRR(cv, cx + w / 2 + g, base - S(6), w, S(6), MathMax(S(1), 1), A(c));
  }

void DrawFull()
  {
   g_menuUp = false;
   SetCanvasY(0);
   EnsureCanvasSize(g_W, g_H);
   g_cv.Erase(A(P_PAGE));
   ArrayResize(g_hits, 0);

   int W = g_W, H = g_H;
   int pad = S(18), gap = S(8);

   //--- header
   int hy = pad, bh = S(38);
   int bx = pad;
   Btn(g_cv, bx, hy, bh, bh, g_hover == K_PREV);
   Chevron(g_cv, bx + bh / 2, hy + bh / 2, -1, P_TEXT);
   AddHit(g_hits, K_PREV, bx, hy, bh, bh);
   string title = MONTHS[g_month - 1] + " " + IntegerToString(g_year);
   int tWide = MathMax(TW(g_cv, title, 14, FW_BOLD), TW(g_cv, "September 2026", 14, FW_BOLD));
   int tx = bx + bh + S(18);
   T(g_cv, tx + tWide / 2, hy + bh / 2, title, 14, P_TEXT, TA_CENTER | TA_VCENTER, FW_BOLD);
   int nx = tx + tWide + S(18);
   Btn(g_cv, nx, hy, bh, bh, g_hover == K_NEXT);
   Chevron(g_cv, nx + bh / 2, hy + bh / 2, +1, P_TEXT);
   AddHit(g_hits, K_NEXT, nx, hy, bh, bh);

   // right side: [$|R] [ranking] [theme] [This month] [minimise]
   int rx = W - pad - bh;
   Btn(g_cv, rx, hy, bh, bh, g_hover == K_MINI);
   MinIcon(g_cv, rx + bh / 2, hy + bh / 2, false);
   AddHit(g_hits, K_MINI, rx, hy, bh, bh);
   rx -= S(10);
   string tmTxt = "This month";
   int tmW = TW(g_cv, tmTxt, 10, FW_SEMIBOLD) + S(30);
   rx -= tmW;
   Btn(g_cv, rx, hy, tmW, bh, g_hover == K_THIS);
   T(g_cv, rx + tmW / 2, hy + bh / 2, tmTxt, 10, P_TEXT, TA_CENTER | TA_VCENTER, FW_SEMIBOLD);
   AddHit(g_hits, K_THIS, rx, hy, tmW, bh);

   rx -= S(10) + bh;
   Btn(g_cv, rx, hy, bh, bh, g_hover == K_THEME || g_menuOpen);
   ThemeIcon(g_cv, rx + bh / 2, hy + bh / 2);
   AddHit(g_hits, K_THEME, rx, hy, bh, bh);
   g_themeBtnX = rx + bh;
   g_themeBtnY = hy + bh;

   rx -= S(10) + bh;
   Btn(g_cv, rx, hy, bh, bh, g_hover == K_RANK);
   RankIcon(g_cv, rx + bh / 2, hy + bh / 2, P_TEXT);
   AddHit(g_hits, K_RANK, rx, hy, bh, bh);

   int segW = S(88);
   rx -= S(10) + segW;
   UnitToggle(rx, hy, segW, bh);

   //--- dates shown
   MqlDateTime md;
   ZeroMemory(md);
   md.year = g_year; md.mon = g_month; md.day = 1;
   datetime first = StructToTime(md);
   TimeToStruct(first, md);
   MqlDateTime nm;
   ZeroMemory(nm);
   nm.year = (g_month == 12) ? g_year + 1 : g_year; nm.mon = (g_month == 12) ? 1 : g_month + 1; nm.day = 1;
   int dim  = (int)((StructToTime(nm) - first) / 86400);
   int lead = InpWeekStartsMonday ? (md.day_of_week + 6) % 7 : md.day_of_week;
   datetime start = first - lead * 86400;
   int nRows = (lead + dim + 6) / 7;
   int nCells = nRows * 7;

   double pnl[42], val[42];
   int    cnt[42], win[42], rcnt[42];
   ArrayInitialize(pnl, 0); ArrayInitialize(val, 0);
   ArrayInitialize(cnt, 0); ArrayInitialize(win, 0); ArrayInitialize(rcnt, 0);
   int nT = ArraySize(g_trades);
   for(int i = 0; i < nT; i++)
     {
      if(g_trades[i].dayKey < start)
         continue;
      long k = ((long)g_trades[i].dayKey - (long)start) / 86400;
      if(k < 0 || k >= nCells)
         continue;
      pnl[k] += g_trades[i].profit;
      val[k] += Val(g_trades[i]);
      cnt[k]++;
      if(g_trades[i].profit > 0) win[k]++;
      if(g_trades[i].hasR) rcnt[k]++;
     }

   MonthStats ms;
   CalcMonth(ms);

   //--- layout
   int y = hy + bh + S(16);
   int cols = InpShowWeekly ? 8 : 7;
   int wdH = S(28);
   int statsH = S(112);
   bool showStats = InpShowStats;
   if(showStats && (H - y - statsH - S(16) - pad - wdH - gap * (nRows - 1)) / nRows < S(62))
      showStats = false;
   if(showStats)
     {
      StatsRow(g_cv, pad, y, W - 2 * pad, statsH, ms);
      y += statsH + S(16);
     }
   else
     {
      // compact month summary next to the month switcher
      string s = Fmt(ms.netV) + "  ·  " + IntegerToString(ms.n) + " trades";
      if(ms.n > 0)
         s += "  ·  " + DoubleToString(100.0 * ms.wins / ms.n, 1) + "% win";
      if(nx + bh + S(24) + TW(g_cv, s, 10, FW_SEMIBOLD) < rx - S(16))
         T(g_cv, nx + bh + S(24), hy + bh / 2, s, 10, PnlColor(ms.netV), TA_LEFT | TA_VCENTER, FW_SEMIBOLD);
     }

   int colW = (W - 2 * pad - gap * (cols - 1)) / cols;
   for(int c = 0; c < 7; c++)
     {
      int wd = InpWeekStartsMonday ? (c + 1) % 7 : c;
      T(g_cv, pad + c * (colW + gap) + colW / 2, y + wdH / 2, WDAYS[wd], 10, P_SUB, TA_CENTER | TA_VCENTER, FW_SEMIBOLD);
     }
   if(InpShowWeekly)
      T(g_cv, pad + 7 * (colW + gap) + colW / 2, y + wdH / 2, "Week", 10, P_SUB, TA_CENTER | TA_VCENTER, FW_SEMIBOLD);
   y += wdH + S(4);

   int ch = MathMax((H - pad - y - gap * (nRows - 1)) / nRows, S(50));
   datetime today = TodayKey();
   double pt = (colW >= S(120)) ? 13 : 11;     // pnl font size

   for(int i = 0; i < 42; i++)
     {
      cellTrades[i] = 0;
      cellDate[i] = 0;
     }
   for(int i = 0; i < nCells; i++)
     {
      int r = i / 7, c = i % 7;
      int x = pad + c * (colW + gap), cy = y + r * (ch + gap);
      datetime d = start + i * 86400;
      MqlDateTime dd;
      TimeToStruct(d, dd);
      bool inMonth = (dd.mon == g_month);
      bool hov = (g_hover == K_CELL + i) && cnt[i] > 0;
      cellDate[i] = d;
      cellTrades[i] = cnt[i];
      AddHit(g_hits, K_CELL + i, x, cy, colW, ch);

      // colour by the value on screen: money in $ mode, R in R mode
      double dv = g_unitR ? (rcnt[i] > 0 ? val[i] : 0.0) : pnl[i];
      color fill = P_CARD, bd = P_BORDER;
      if(cnt[i] > 0)
        {
         if(dv > 0.0049)       { fill = P_WIN_BG;  bd = P_WIN_BD; }
         else if(dv < -0.0049) { fill = P_LOSS_BG; bd = P_LOSS_BD; }
         else                      { fill = P_BE_BG;   bd = P_BORDER; }
        }
      if(hov)
         bd = P_HOVER;
      if(d == today)
         Card(g_cv, x, cy, colW, ch, S(10), fill, P_ACCENT, MathMax(S(2), 2));
      else
         Card(g_cv, x, cy, colW, ch, S(10), fill, bd);
      if(!inMonth && cnt[i] == 0)       // fade days outside the month
         FillRR(g_cv, x, cy, colW, ch, S(10), A(P_PAGE, 120));

      T(g_cv, x + colW - S(12), cy + S(10), IntegerToString(dd.day), 10,
        d == today ? P_ACCENT : (inMonth ? P_MUTED : P_FADED), TA_RIGHT | TA_TOP, FW_SEMIBOLD);

      if(cnt[i] > 0)
        {
         int tx = x + S(12);
         string vs = (g_unitR && rcnt[i] == 0) ? "—" : Fmt(val[i]);
         double cp = pt;
         while(cp > 9 && TW(g_cv, vs, cp, FW_BOLD) > colW - S(20))
            cp -= 1;
         int midY = cy + ch / 2 + S(4);
         T(g_cv, tx, midY, vs, cp, PnlColor(dv), TA_LEFT | TA_VCENTER, FW_BOLD);
         string sub = IntegerToString(cnt[i]) + (cnt[i] == 1 ? " trade" : " trades") + " · " +
                      DoubleToString(100.0 * win[i] / cnt[i], 0) + "%";
         if(cy + ch - (midY + S(20)) >= S(8))
            T(g_cv, tx, midY + S(20), Fit(g_cv, sub, colW - S(20), 9), 9, P_SUB, TA_LEFT | TA_VCENTER);
        }
     }

   //--- weekly column
   if(InpShowWeekly)
      for(int r = 0; r < nRows; r++)
        {
         double wv = 0;
         int wd = 0, wr = 0;
         for(int c = 0; c < 7; c++)
           {
            int k = r * 7 + c;
            wv += val[k];
            if(cnt[k] > 0) wd++;
            wr += rcnt[k];
           }
         int x = pad + 7 * (colW + gap), cy = y + r * (ch + gap);
         Card(g_cv, x, cy, colW, ch, S(10), P_WEEK_BG, P_BORDER);
         T(g_cv, x + S(12), cy + S(12), "Week " + IntegerToString(r + 1), 9, P_MUTED, TA_LEFT | TA_TOP, FW_SEMIBOLD);
         string vs = (g_unitR && wd > 0 && wr == 0) ? "—" : Fmt(wv);
         double cp = pt;
         while(cp > 9 && TW(g_cv, vs, cp, FW_BOLD) > colW - S(20))
            cp -= 1;
         int midY = cy + ch / 2 + S(4);
         T(g_cv, x + S(12), midY, vs, cp, PnlColor(wv), TA_LEFT | TA_VCENTER, FW_BOLD);
         if(cy + ch - (midY + S(20)) >= S(8))
            T(g_cv, x + S(12), midY + S(20), IntegerToString(wd) + (wd == 1 ? " day" : " days"), 9, P_MUTED, TA_LEFT | TA_VCENTER);
        }

   if(g_menuOpen)
      ThemeMenu();
   g_cv.Update(false);
  }

//+------------------------------------------------------------------+
//| Minimised view: one week in a strip at the top of the chart      |
//+------------------------------------------------------------------+
void DrawMini()
  {
   int pad = S(10), bh = S(32), gap = S(6), cellH = S(62);
   int stripH = pad + bh + S(8) + cellH + pad;
   int menuH  = g_menuOpen ? MenuHeight() + S(14) : 0;
   bool bottom = (InpMiniPos == MINI_BOTTOM);
   int cvH = MathMin(stripH + menuH, MathMax(g_H, stripH));
   if(bottom)
      menuH = cvH - stripH;
   EnsureCanvasSize(g_W, cvH);                // the theme menu hangs below (top) or above (bottom) the strip
   SetCanvasY(bottom ? MathMax(g_H - cvH, 0) : 0);
   g_menuUp = bottom;
   int oy = bottom ? menuH : 0;               // strip's y inside the canvas
   g_cv.Erase(0);
   g_cv.FillRectangle(0, oy, g_W - 1, oy + stripH - 1, A(P_PAGE));
   int ly = bottom ? oy : oy + stripH - 1;    // divider on the side facing the chart
   g_cv.FillRectangle(0, ly, g_W - 1, ly, A(P_BORDER));
   ArrayResize(g_hits, 0);
   int W = g_W, hy = oy + pad;

   //--- week switcher
   int bx = pad;
   Btn(g_cv, bx, hy, bh, bh, g_hover == K_PREV);
   Chevron(g_cv, bx + bh / 2, hy + bh / 2, -1, P_TEXT);
   AddHit(g_hits, K_PREV, bx, hy, bh, bh);
   string lbl = WeekLabel(g_miniStart);
   int tx = bx + bh + S(14);
   T(g_cv, tx, hy + bh / 2, lbl, 12, P_TEXT, TA_LEFT | TA_VCENTER, FW_BOLD);
   int nx = tx + TW(g_cv, lbl, 12, FW_BOLD) + S(14);
   Btn(g_cv, nx, hy, bh, bh, g_hover == K_NEXT);
   Chevron(g_cv, nx + bh / 2, hy + bh / 2, +1, P_TEXT);
   AddHit(g_hits, K_NEXT, nx, hy, bh, bh);
   string twTxt = "This week";
   int twW = TW(g_cv, twTxt, 9.5, FW_SEMIBOLD) + S(24), twX = nx + bh + S(10);
   Btn(g_cv, twX, hy, twW, bh, g_hover == K_THIS);
   T(g_cv, twX + twW / 2, hy + bh / 2, twTxt, 9.5, P_TEXT, TA_CENTER | TA_VCENTER, FW_SEMIBOLD);
   AddHit(g_hits, K_THIS, twX, hy, twW, bh);

   //--- right side: [$|R] [ranking] [theme] [expand]
   int rx = W - pad - bh;
   Btn(g_cv, rx, hy, bh, bh, g_hover == K_MINI);
   MinIcon(g_cv, rx + bh / 2, hy + bh / 2, true);
   AddHit(g_hits, K_MINI, rx, hy, bh, bh);
   rx -= S(8) + bh;
   Btn(g_cv, rx, hy, bh, bh, g_hover == K_THEME || g_menuOpen);
   ThemeIcon(g_cv, rx + bh / 2, hy + bh / 2);
   AddHit(g_hits, K_THEME, rx, hy, bh, bh);
   g_themeBtnX = rx + bh;
   g_themeBtnY = hy + bh;
   rx -= S(8) + bh;
   Btn(g_cv, rx, hy, bh, bh, g_hover == K_RANK);
   RankIcon(g_cv, rx + bh / 2, hy + bh / 2, P_TEXT);
   AddHit(g_hits, K_RANK, rx, hy, bh, bh);
   int segW = S(80);
   rx -= S(8) + segW;
   UnitToggle(rx, hy, segW, bh);

   //--- the week's days
   double pnl[7], val[7];
   int    cnt[7], win[7], rcnt[7];
   ArrayInitialize(pnl, 0); ArrayInitialize(val, 0);
   ArrayInitialize(cnt, 0); ArrayInitialize(win, 0); ArrayInitialize(rcnt, 0);
   int nT = ArraySize(g_trades);
   for(int i = 0; i < nT; i++)
     {
      if(g_trades[i].dayKey < g_miniStart)
         continue;
      long k = ((long)g_trades[i].dayKey - (long)g_miniStart) / 86400;
      if(k < 0 || k >= 7)
         continue;
      pnl[k] += g_trades[i].profit;
      val[k] += Val(g_trades[i]);
      cnt[k]++;
      if(g_trades[i].profit > 0) win[k]++;
      if(g_trades[i].hasR) rcnt[k]++;
     }
   for(int i = 0; i < 42; i++)
     {
      cellTrades[i] = 0;
      cellDate[i] = 0;
     }

   int cy = hy + bh + S(8);
   int colW = (W - 2 * pad - gap * 7) / 8;
   datetime today = TodayKey();
   double wv = 0;
   int wd = 0, wr = 0;
   for(int i = 0; i < 7; i++)
     {
      datetime d = g_miniStart + i * 86400;
      int x = pad + i * (colW + gap);
      MqlDateTime dd;
      TimeToStruct(d, dd);
      cellDate[i] = d;
      cellTrades[i] = cnt[i];
      AddHit(g_hits, K_CELL + i, x, cy, colW, cellH);
      wv += val[i];
      wr += rcnt[i];
      if(cnt[i] > 0) wd++;

      double dv = g_unitR ? (rcnt[i] > 0 ? val[i] : 0.0) : pnl[i];
      color fill = P_CARD, bd = P_BORDER;
      if(cnt[i] > 0)
        {
         if(dv > 0.0049)       { fill = P_WIN_BG;  bd = P_WIN_BD; }
         else if(dv < -0.0049) { fill = P_LOSS_BG; bd = P_LOSS_BD; }
         else                  { fill = P_BE_BG;   bd = P_BORDER; }
        }
      if(g_hover == K_CELL + i && cnt[i] > 0)
         bd = P_HOVER;
      if(d == today)
         Card(g_cv, x, cy, colW, cellH, S(9), fill, P_ACCENT, MathMax(S(2), 2));
      else
         Card(g_cv, x, cy, colW, cellH, S(9), fill, bd);

      T(g_cv, x + S(10), cy + S(8), WDAYS[dd.day_of_week] + " " + IntegerToString(dd.day), 8.5,
        d == today ? P_ACCENT : P_MUTED, TA_LEFT | TA_TOP, FW_SEMIBOLD);
      if(cnt[i] > 0)
        {
         string vs = (g_unitR && rcnt[i] == 0) ? "—" : Fmt(val[i]);
         double cp = 11;
         while(cp > 8 && TW(g_cv, vs, cp, FW_BOLD) > colW - S(18))
            cp -= 1;
         T(g_cv, x + S(10), cy + S(34), vs, cp, PnlColor(dv), TA_LEFT | TA_VCENTER, FW_BOLD);
         string sub = IntegerToString(cnt[i]) + (cnt[i] == 1 ? " trade" : " trades") + " · " +
                      DoubleToString(100.0 * win[i] / cnt[i], 0) + "%";
         T(g_cv, x + S(10), cy + cellH - S(12), Fit(g_cv, sub, colW - S(18), 8), 8, P_SUB, TA_LEFT | TA_VCENTER);
        }
     }

   //--- week total
   int x = pad + 7 * (colW + gap);
   Card(g_cv, x, cy, colW, cellH, S(9), P_WEEK_BG, P_BORDER);
   T(g_cv, x + S(10), cy + S(8), "Week", 8.5, P_MUTED, TA_LEFT | TA_TOP, FW_SEMIBOLD);
   string ws = (g_unitR && wd > 0 && wr == 0) ? "—" : Fmt(wv);
   double wp = 11;
   while(wp > 8 && TW(g_cv, ws, wp, FW_BOLD) > colW - S(18))
      wp -= 1;
   T(g_cv, x + S(10), cy + S(34), ws, wp, PnlColor(wv), TA_LEFT | TA_VCENTER, FW_BOLD);
   T(g_cv, x + S(10), cy + cellH - S(12), IntegerToString(wd) + (wd == 1 ? " day" : " days"), 8, P_MUTED, TA_LEFT | TA_VCENTER);

   if(g_menuOpen)
      ThemeMenu();
   g_cv.Update(false);
  }

void DrawMain()
  {
   if(g_W <= 0 || g_H <= 0)
      return;
   if(g_mini)
      DrawMini();
   else
      DrawFull();
  }

// candles, scrolling and background follow the view: hidden behind the full dashboard, back when minimised
void ApplyChartMode()
  {
   bool hide = InpHidePriceChart && !g_mini;
   ChartSetInteger(0, CHART_SHOW, hide ? false : (g_prevShow != 0));
   ChartSetInteger(0, CHART_MOUSE_SCROLL, (hide || g_mvOn) ? false : (g_prevScroll != 0));
   ChartSetInteger(0, CHART_COLOR_BACKGROUND, g_mini ? (color)g_prevBg : P_PAGE);
  }

//+------------------------------------------------------------------+
//| Day modal (ref 2, restyled)                                      |
//+------------------------------------------------------------------+
void DayTrades(datetime day, int &idx[])
  {
   ArrayResize(idx, 0);
   int n = 0, nT = ArraySize(g_trades);
   for(int i = 0; i < nT; i++)
      if(g_trades[i].dayKey == day)
        {
         ArrayResize(idx, n + 1, 64);
         idx[n++] = i;
        }
   for(int a = 1; a < n; a++)
     {
      int v = idx[a], b = a - 1;
      while(b >= 0 && g_trades[idx[b]].closeTime > g_trades[v].closeTime)
        {
         idx[b + 1] = idx[b];
         b--;
        }
      idx[b + 1] = v;
     }
  }

// compare two trades for the active sort column; trades without R always go last on the R column
int CompareTrades(int ia, int ib)
  {
   if(g_sortCol == 5 && g_trades[ia].hasR != g_trades[ib].hasR)
      return g_trades[ia].hasR ? -1 : 1;
   int c = 0;
   switch(g_sortCol)
     {
      case 1: c = StringCompare(g_trades[ia].symbol, g_trades[ib].symbol, false); break;
      case 2: c = g_trades[ia].dir - g_trades[ib].dir; break;
      case 3: c = (g_trades[ia].lots < g_trades[ib].lots) ? -1 : (g_trades[ia].lots > g_trades[ib].lots ? 1 : 0); break;
      case 4: c = (g_trades[ia].profit < g_trades[ib].profit) ? -1 : (g_trades[ia].profit > g_trades[ib].profit ? 1 : 0); break;
      case 5: c = (g_trades[ia].r < g_trades[ib].r) ? -1 : (g_trades[ia].r > g_trades[ib].r ? 1 : 0); break;
      case 6: c = StringCompare(g_trades[ia].comment, g_trades[ib].comment, false); break;
     }
   if(c != 0)
      return g_sortDesc ? -c : c;
   // ties (and the Time column) fall back to close time
   int t = (g_trades[ia].closeTime < g_trades[ib].closeTime) ? -1 : (g_trades[ia].closeTime > g_trades[ib].closeTime ? 1 : 0);
   return (g_sortCol == 0 && g_sortDesc) ? -t : t;
  }

// trades of a day in the order shown in the table
void SortedDayTrades(datetime day, int &idx[])
  {
   DayTrades(day, idx);
   int n = ArraySize(idx);
   for(int a = 1; a < n; a++)
     {
      int v = idx[a], b = a - 1;
      while(b >= 0 && CompareTrades(idx[b], v) > 0)
        {
         idx[b + 1] = idx[b];
         b--;
        }
      idx[b + 1] = v;
     }
  }

void SetSort(int col)
  {
   if(col == g_sortCol)
      g_sortDesc = !g_sortDesc;
   else
     {
      g_sortCol = col;
      g_sortDesc = (col == 3 || col == 4 || col == 5);   // numbers start largest first
     }
   g_off = 0;
   GlobalVariableSet(GvKey("sortCol"), g_sortCol);
   GlobalVariableSet(GvKey("sortDesc"), g_sortDesc ? 1.0 : 0.0);
  }

void SortArrow(CCanvas &cv, int cx, int cy, bool desc, color c)
  {
   int s = MathMax(S(3.5), 3), t = MathMax(S(1.6), 2);
   int d = desc ? 1 : -1;
   Line(cv, cx - s, cy - d * s / 2, cx, cy + d * s / 2, c, t);
   Line(cv, cx, cy + d * s / 2, cx + s, cy - d * s / 2, c, t);
  }

datetime AdjacentTradeDay(datetime from, int dir)
  {
   datetime best = 0;
   int n = ArraySize(g_trades);
   for(int i = 0; i < n; i++)
     {
      datetime d = g_trades[i].dayKey;
      if(dir > 0 && d > from && (best == 0 || d < best)) best = d;
      if(dir < 0 && d < from && (best == 0 || d > best)) best = d;
     }
   return best;
  }

void MiniStat(CCanvas &cv, int x, int y, int w, int h, string label, string value, color vc)
  {
   FillRR(cv, x, y, w, h, S(10), A(P_SEG));
   T(cv, x + w / 2, y + S(20), label, 9, P_MUTED, TA_CENTER | TA_VCENTER);
   T(cv, x + w / 2, y + h - S(22), Fit(cv, value, w - S(12), 12, FW_SEMIBOLD), 12, vc, TA_CENTER | TA_VCENTER, FW_SEMIBOLD);
  }

string Price(double p, int digits) { return (p > 0) ? DoubleToString(p, digits) : "—"; }

//+------------------------------------------------------------------+
//| Strategy ranking                                                 |
//+------------------------------------------------------------------+
struct GroupRec
  {
   string            key, name, sub, cmt;
   long              magic;
   bool              multiMagic, multiCmt;
   int               n, wins, losses, rN;
   double            netV, winV, lossV;
  };

bool InScope(int i)
  {
   if(g_rankAll)
      return true;
   MqlDateTime t;
   TimeToStruct(g_trades[i].dayKey, t);
   return (t.year == g_year && t.mon == g_month);
  }

string CmtLabel(string c)  { return (c == "") ? "(no comment)" : c; }
string MagicLabel(long m)  { return (m == 0) ? "Manual" : "Magic " + IntegerToString(m); }
string ScopeLabel()        { return g_rankAll ? "All time" : MONTHS[g_month - 1] + " " + IntegerToString(g_year); }

string GroupKeyOf(int i)
  {
   string c = CmtLabel(g_trades[i].entryCmt);
   if(g_groupBy == 1)
      return IntegerToString(g_trades[i].magic);
   if(g_groupBy == 2)
      return c;
   return IntegerToString(g_trades[i].magic) + "\n" + c;
  }

double GroupAvg(const GroupRec &g)
  {
   int d = g_unitR ? g.rN : g.n;
   return (d > 0) ? g.netV / d : 0;
  }

double GroupMetric(const GroupRec &g, int col)
  {
   switch(col)
     {
      case 2: return g.n;
      case 3: return (g.n > 0) ? (double)g.wins / g.n : 0;
      case 4: return (g.lossV < 0) ? g.winV / -g.lossV : (g.winV > 0 ? 1e12 : 0);
      case 5: return GroupAvg(g);
     }
   return g.netV;
  }

int CompareGroups(GroupRec &g[], int a, int b)
  {
   int c = 0;
   if(g_rSortCol == 1)
      c = StringCompare(g[a].name, g[b].name, false);
   else
     {
      double va = GroupMetric(g[a], g_rSortCol), vb = GroupMetric(g[b], g_rSortCol);
      c = (va < vb) ? -1 : (va > vb ? 1 : 0);
     }
   if(c != 0)
      return g_rSortDesc ? -c : c;
   if(g[a].netV != g[b].netV)
      return (g[a].netV > g[b].netV) ? -1 : 1;
   return StringCompare(g[a].name, g[b].name, false);
  }

// groups of the current period; ord = display order, rank = position by net result
void BuildGroups(GroupRec &g[], int &ord[], int &rank[])
  {
   ArrayResize(g, 0);
   CHashMap<string, int> map;
   int ng = 0, nT = ArraySize(g_trades);
   for(int i = 0; i < nT; i++)
     {
      if(!InScope(i))
         continue;
      string k = GroupKeyOf(i);
      string c = CmtLabel(g_trades[i].entryCmt);
      int gi;
      if(!map.TryGetValue(k, gi))
        {
         gi = ng++;
         ArrayResize(g, ng, 32);
         g[gi].key = k; g[gi].cmt = c; g[gi].magic = g_trades[i].magic;
         g[gi].multiMagic = false; g[gi].multiCmt = false;
         g[gi].n = 0; g[gi].wins = 0; g[gi].losses = 0; g[gi].rN = 0;
         g[gi].netV = 0; g[gi].winV = 0; g[gi].lossV = 0;
         map.Add(k, gi);
        }
      else
        {
         if(g[gi].magic != g_trades[i].magic) g[gi].multiMagic = true;
         if(g[gi].cmt != c)                   g[gi].multiCmt = true;
        }
      double p = g_trades[i].profit, v = Val(g_trades[i]);
      g[gi].n++;
      if(p > 0) g[gi].wins++; else if(p < 0) g[gi].losses++;
      g[gi].netV += v;
      if(v > 0) g[gi].winV += v; else if(v < 0) g[gi].lossV += v;
      if(g_trades[i].hasR) g[gi].rN++;
     }
   for(int i = 0; i < ng; i++)
     {
      if(g_groupBy == 1)
        {
         g[i].name = MagicLabel(g[i].magic);
         g[i].sub  = g[i].multiCmt ? "Several comments" : g[i].cmt;
        }
      else if(g_groupBy == 2)
        {
         g[i].name = g[i].cmt;
         g[i].sub  = g[i].multiMagic ? "Several magic numbers" : MagicLabel(g[i].magic);
        }
      else
        {
         g[i].name = g[i].cmt;
         g[i].sub  = MagicLabel(g[i].magic);
        }
     }
   ArrayResize(ord, ng);
   ArrayResize(rank, ng);
   for(int i = 0; i < ng; i++)
     {
      ord[i] = i;
      int rk = 1;
      for(int j = 0; j < ng; j++)
         if(g[j].netV > g[i].netV + 1e-9)
            rk++;
      rank[i] = rk;
     }
   for(int a = 1; a < ng; a++)
     {
      int v = ord[a], b = a - 1;
      while(b >= 0 && CompareGroups(g, ord[b], v) > 0)
        {
         ord[b + 1] = ord[b];
         b--;
        }
      ord[b + 1] = v;
     }
  }

void SortIdx(int &idx[])
  {
   int n = ArraySize(idx);
   for(int a = 1; a < n; a++)
     {
      int v = idx[a], b = a - 1;
      while(b >= 0 && CompareTrades(idx[b], v) > 0)
        {
         idx[b + 1] = idx[b];
         b--;
        }
      idx[b + 1] = v;
     }
  }

// trades shown in the trade view: one day, or one strategy of the ranking
void ModalTrades(int &idx[])
  {
   if(g_view != V_GROUP)
     {
      SortedDayTrades(g_modalDay, idx);
      return;
     }
   ArrayResize(idx, 0);
   int n = 0, nT = ArraySize(g_trades);
   for(int i = 0; i < nT; i++)
      if(InScope(i) && GroupKeyOf(i) == g_groupKey)
        {
         ArrayResize(idx, n + 1, 256);
         idx[n++] = i;
        }
   SortIdx(idx);
  }

void GroupTitle(string &name, string &sub)
  {
   GroupRec g[];
   int ord[], rank[];
   BuildGroups(g, ord, rank);
   name = g_groupKey;
   sub = "";
   for(int i = 0; i < ArraySize(g); i++)
      if(g[i].key == g_groupKey)
        {
         name = g[i].name;
         sub  = g[i].sub + "  ·  Rank #" + IntegerToString(rank[i]);
         break;
        }
  }

string TimeCell(datetime t)
  {
   MqlDateTime c;
   TimeToStruct(t, c);
   string hm = TwoDigits(c.hour) + ":" + TwoDigits(c.min);
   if(g_view != V_GROUP)
      return hm;
   return TwoDigits(c.day) + " " + StringSubstr(MONTHS[c.mon - 1], 0, 3) + " " + hm;
  }

int SegWidth(string &labels[])
  {
   int tot = 2 * S(4);
   for(int i = 0; i < ArraySize(labels); i++)
      tot += TW(g_mv, labels[i], 9.5, FW_SEMIBOLD) + S(26);
   return tot;
  }

void Segmented(int x, int y, int h, string &labels[], int active, int baseKey)
  {
   int pad = S(4);
   Card(g_mv, x, y, SegWidth(labels), h, S(10), P_SEG, P_BORDER);
   int cx = x + pad;
   for(int i = 0; i < ArraySize(labels); i++)
     {
      int w = TW(g_mv, labels[i], 9.5, FW_SEMIBOLD) + S(26);
      if(i == active)
         Card(g_mv, cx, y + pad, w, h - 2 * pad, S(7), P_CARD, P_BORDER);
      bool hv = (g_mHover == baseKey + i);
      T(g_mv, cx + w / 2, y + h / 2, labels[i], 9.5, i == active ? P_TEXT : (hv ? P_SUB : P_MUTED),
        TA_CENTER | TA_VCENTER, FW_SEMIBOLD);
      AddHit(g_mhits, baseKey + i, cx, y, w, h);
      cx += w;
     }
  }

void CloseX(int cbx, int hy, int bh)
  {
   if(g_mHover == M_CLOSE)
      FillRR(g_mv, cbx, hy, bh, bh, S(9), A(P_SEG));
   int cc = S(6);
   Line(g_mv, cbx + bh / 2 - cc, hy + bh / 2 - cc, cbx + bh / 2 + cc, hy + bh / 2 + cc, P_MUTED, MathMax(S(2), 2));
   Line(g_mv, cbx + bh / 2 + cc, hy + bh / 2 - cc, cbx + bh / 2 - cc, hy + bh / 2 + cc, P_MUTED, MathMax(S(2), 2));
   AddHit(g_mhits, M_CLOSE, cbx, hy, bh, bh);
  }

void ModalFrame(int &mx, int &my, int &mw, int &mh)
  {
   g_mv.Erase(A(clrBlack, (uchar)(g_dark ? 150 : 95)));
   ArrayResize(g_mhits, 0);
   mw = MathMin(S(1080), g_W - S(40));
   mh = MathMin(S(740), g_H - S(40));
   mx = (g_W - mw) / 2;
   my = (g_H - mh) / 2;
   for(int s = 3; s >= 1; s--)
      FillRR(g_mv, mx - s * S(2), my - s * S(2) + S(6), mw + s * S(4), mh + s * S(4), S(16) + s * S(2), A(clrBlack, 14));
   Card(g_mv, mx, my, mw, mh, S(16), P_CARD, P_BORDER);
   AddHit(g_mhits, M_BODY, mx, my, mw, mh);
  }

void Scrollbar(int sx, int top, int trH, int n, int vis, int off)
  {
   int maxOff = MathMax(n - vis, 1);
   g_trackY = top;
   FillRR(g_mv, sx, top, S(5), trH, S(3), A(P_SEG));
   g_thumbH = MathMax(trH * vis / n, S(24));
   g_thumbY = top + (int)((trH - g_thumbH) * (double)off / maxOff);
   FillRR(g_mv, sx, g_thumbY, S(5), g_thumbH, S(3), A(P_TRACK));
   AddHit(g_mhits, M_TRACK, sx - S(6), top, S(16), trH);
  }

void DrawRanking()
  {
   int mx, my, mw, mh;
   ModalFrame(mx, my, mw, mh);

   GroupRec g[];
   int ord[], rank[];
   BuildGroups(g, ord, rank);
   int ng = ArraySize(ord), tn = 0;
   double maxAbs = 0;
   for(int i = 0; i < ng; i++)
     {
      tn += g[i].n;
      maxAbs = MathMax(maxAbs, MathAbs(g[i].netV));
     }

   //--- header
   int hy = my + S(18), bh = S(34);
   FillRR(g_mv, mx + S(20), hy, bh, bh, S(9), A(P_SEG));
   RankIcon(g_mv, mx + S(20) + bh / 2, hy + bh / 2, P_ACCENT);
   T(g_mv, mx + S(20) + bh + S(14), hy + bh / 2, "Strategy ranking", 14, P_TEXT, TA_LEFT | TA_VCENTER, FW_BOLD);
   CloseX(mx + mw - S(20) - bh, hy, bh);
   g_mv.FillRectangle(mx + 1, my + S(70), mx + mw - 2, my + S(70), A(P_BORDER));

   //--- period and grouping switches
   int cy = my + S(86), ch = S(34);
   string gl[3];
   gl[0] = "Magic + Comment"; gl[1] = "Magic"; gl[2] = "Comment";
   string sl[2];
   sl[0] = StringSubstr(MONTHS[g_month - 1], 0, 3) + " " + IntegerToString(g_year); sl[1] = "All time";
   int gw = SegWidth(gl), sw = SegWidth(sl);
   int gx = mx + mw - S(24) - gw, sx = gx - S(10) - sw;
   Segmented(gx, cy, ch, gl, g_groupBy, R_GRP);
   Segmented(sx, cy, ch, sl, g_rankAll ? 1 : 0, R_SCOPE);
   string info = IntegerToString(ng) + (ng == 1 ? " strategy" : " strategies") + "  ·  " +
                 IntegerToString(tn) + " trades  ·  " + ScopeLabel();
   T(g_mv, mx + S(24), cy + ch / 2, Fit(g_mv, info, sx - S(16) - (mx + S(24)), 10), 10, P_SUB, TA_LEFT | TA_VCENTER);

   //--- table
   int tx = mx + S(20), ty = cy + ch + S(18), tw = mw - S(40), th = my + mh - S(20) - ty;
   Card(g_mv, tx, ty, tw, th, S(12), P_CARD, P_BORDER);
   double cf[7] = {0.025, 0.08, 0.44, 0.52, 0.60, 0.68, 0.78};
   string cn[7] = {"#", "Strategy", "Trades", "Win %", "PF", "Avg", "Net"};
   int hdrY = ty + S(22);
   for(int c = 0; c < 7; c++)
     {
      int hx  = tx + (int)(tw * cf[c]);
      int hx2 = (c < 6) ? tx + (int)(tw * cf[c + 1]) : tx + tw - S(6);
      if(c == 0)
        {
         T(g_mv, hx + S(12), hdrY, cn[c], 9, P_MUTED, TA_CENTER | TA_VCENTER, FW_SEMIBOLD);
         continue;
        }
      bool active = (c == g_rSortCol), hh = (g_mHover == R_HDR + c);
      if(hh)
         FillRR(g_mv, hx - S(8), hdrY - S(13), hx2 - hx, S(26), S(7), A(P_SEG));
      color hc = (active || hh) ? P_TEXT : P_MUTED;
      if(c == 6)
        {
         int nx = tx + tw - S(20);
         T(g_mv, nx, hdrY, cn[c], 9, hc, TA_RIGHT | TA_VCENTER, FW_SEMIBOLD);
         if(active)
            SortArrow(g_mv, nx - TW(g_mv, cn[c], 9, FW_SEMIBOLD) - S(10), hdrY, g_rSortDesc, P_ACCENT);
        }
      else
        {
         T(g_mv, hx, hdrY, cn[c], 9, hc, TA_LEFT | TA_VCENTER, FW_SEMIBOLD);
         if(active)
            SortArrow(g_mv, hx + TW(g_mv, cn[c], 9, FW_SEMIBOLD) + S(10), hdrY, g_rSortDesc, P_ACCENT);
        }
      AddHit(g_mhits, R_HDR + c, hx - S(8), hdrY - S(15), hx2 - hx, S(30));
     }
   g_mv.FillRectangle(tx + 1, ty + S(44), tx + tw - 2, ty + S(44), A(P_BORDER));

   int rowH = S(54), rowsTop = ty + S(46), rowsBot = ty + th - S(6);
   g_rVis = MathMax((rowsBot - rowsTop) / rowH, 1);
   int maxOff = MathMax(ng - g_rVis, 0);
   if(g_rOff > maxOff) g_rOff = maxOff;
   if(g_rOff < 0)      g_rOff = 0;
   AddHit(g_mhits, R_ROWS, tx, rowsTop, tw, rowsBot - rowsTop);
   int sbW = (ng > g_rVis) ? S(14) : 0;

   if(ng == 0)
      T(g_mv, tx + tw / 2, rowsTop + S(40), "No closed trades in " + (g_rankAll ? "the account history" : ScopeLabel()),
        10, P_MUTED, TA_CENTER | TA_VCENTER);

   color medal[3];
   medal[0] = C'234,179,8'; medal[1] = C'148,163,184'; medal[2] = C'205,127,50';
   for(int r = 0; r < g_rVis && g_rOff + r < ng; r++)
     {
      int p = g_rOff + r, gi = ord[p];
      int top = rowsTop + r * rowH, ry = top + rowH / 2;
      if(g_mHover == R_ROW + p)
         FillRR(g_mv, tx + S(6), top + S(3), tw - S(12) - sbW, rowH - S(6), S(8), A(P_SEG));
      AddHit(g_mhits, R_ROW + p, tx, top, tw - sbW, rowH);

      // rank (medals for the top three profitable strategies)
      int bxc = tx + (int)(tw * cf[0]) + S(12), rk = rank[gi];
      if(rk <= 3 && g[gi].netV > 0.0049)
        {
         Disc(g_mv, bxc, ry, S(13), A(medal[rk - 1]));
         T(g_mv, bxc, ry, IntegerToString(rk), 9.5, clrWhite, TA_CENTER | TA_VCENTER, FW_BOLD);
        }
      else
         T(g_mv, bxc, ry, IntegerToString(rk), 9.5, P_MUTED, TA_CENTER | TA_VCENTER, FW_SEMIBOLD);

      // strategy name + magic / comment
      int sx0 = tx + (int)(tw * cf[1]), swid = (int)(tw * (cf[2] - cf[1])) - S(14);
      T(g_mv, sx0, ry - S(9), Fit(g_mv, g[gi].name, swid, 10.5, FW_SEMIBOLD), 10.5, P_TEXT, TA_LEFT | TA_VCENTER, FW_SEMIBOLD);
      T(g_mv, sx0, ry + S(11), Fit(g_mv, g[gi].sub, swid, 8.5), 8.5, P_MUTED, TA_LEFT | TA_VCENTER);

      bool noR = g_unitR && g[gi].rN == 0;
      double avg = GroupAvg(g[gi]);
      string pf = (g[gi].lossV < 0) ? DoubleToString(g[gi].winV / -g[gi].lossV, 2) : (g[gi].winV > 0 ? "∞" : "—");
      T(g_mv, tx + (int)(tw * cf[2]), ry, IntegerToString(g[gi].n), 10, P_TEXT, TA_LEFT | TA_VCENTER);
      T(g_mv, tx + (int)(tw * cf[3]), ry, DoubleToString(100.0 * g[gi].wins / MathMax(g[gi].n, 1), 1) + "%", 10, P_TEXT, TA_LEFT | TA_VCENTER);
      T(g_mv, tx + (int)(tw * cf[4]), ry, pf, 10, P_TEXT, TA_LEFT | TA_VCENTER);
      T(g_mv, tx + (int)(tw * cf[5]), ry, noR ? "—" : Fmt(avg), 10, noR ? P_FADED : PnlColor(avg), TA_LEFT | TA_VCENTER, FW_SEMIBOLD);

      // net: bar sized against the biggest result, then the value
      int bx = tx + (int)(tw * cf[6]), bwid = (int)(tw * 0.085);
      FillRR(g_mv, bx, ry - S(3), bwid, S(6), S(3), A(P_SEG));
      if(maxAbs > 0 && !noR)
        {
         int vw = (int)MathRound(bwid * MathAbs(g[gi].netV) / maxAbs);
         if(vw >= S(4))
            FillRR(g_mv, bx, ry - S(3), vw, S(6), S(3), A(g[gi].netV >= 0 ? P_GREEN : P_RED));
        }
      T(g_mv, tx + tw - S(20) - sbW, ry, noR ? "—" : Fmt(g[gi].netV), 11, noR ? P_FADED : PnlColor(g[gi].netV),
        TA_RIGHT | TA_VCENTER, FW_BOLD);

      if(p < ng - 1 && r < g_rVis - 1)
         g_mv.FillRectangle(tx + S(14), top + rowH, tx + tw - S(14) - sbW, top + rowH, A(P_BORDER));
     }

   g_thumbH = 0;
   if(ng > g_rVis)
      Scrollbar(tx + tw - S(12), rowsTop + S(4), g_rVis * rowH - S(8), ng, g_rVis, g_rOff);
   g_mv.Update(false);
  }

void DrawTradeModal()
  {
   if(!g_mvOn)
      return;
   int W = g_W, H = g_H;
   g_mv.Erase(A(clrBlack, (uchar)(g_dark ? 150 : 95)));
   ArrayResize(g_mhits, 0);

   int idx[];
   ModalTrades(idx);
   int n = ArraySize(idx);
   g_dayN = n;

   double totV = 0, tot = 0, totR = 0, best = 0, worst = 0;
   int wins = 0, losses = 0, rN = 0;
   for(int k = 0; k < n; k++)
     {
      double p = g_trades[idx[k]].profit, v = Val(g_trades[idx[k]]);
      tot += p; totV += v;
      if(g_trades[idx[k]].hasR) { totR += g_trades[idx[k]].r; rN++; }
      if(p > 0) wins++; else if(p < 0) losses++;
      if(k == 0 || v > best)  best = v;
      if(k == 0 || v < worst) worst = v;
     }

   //--- frame
   int mw = MathMin(S(1080), W - S(40)), mh = MathMin(S(740), H - S(40));
   int mx = (W - mw) / 2, my = (H - mh) / 2;
   for(int s = 3; s >= 1; s--)
      FillRR(g_mv, mx - s * S(2), my - s * S(2) + S(6), mw + s * S(4), mh + s * S(4), S(16) + s * S(2), A(clrBlack, 14));
   Card(g_mv, mx, my, mw, mh, S(16), P_CARD, P_BORDER);
   AddHit(g_mhits, M_BODY, mx, my, mw, mh);

   //--- header
   int hy = my + S(18), bh = S(34);
   Btn(g_mv, mx + S(20), hy, bh, bh, g_mHover == M_PREV);
   Chevron(g_mv, mx + S(20) + bh / 2, hy + bh / 2, -1, P_TEXT);
   AddHit(g_mhits, M_PREV, mx + S(20), hy, bh, bh);
   Btn(g_mv, mx + S(20) + bh + S(8), hy, bh, bh, g_mHover == M_NEXT);
   Chevron(g_mv, mx + S(20) + bh + S(8) + bh / 2, hy + bh / 2, +1, P_TEXT);
   AddHit(g_mhits, M_NEXT, mx + S(20) + bh + S(8), hy, bh, bh);
   int ttx = mx + S(20) + 2 * bh + S(24);
   int cbx = mx + mw - S(20) - bh;
   if(g_view == V_GROUP)
     {
      string bl = "Ranking";
      int bw2 = TW(g_mv, bl, 10, FW_SEMIBOLD) + S(40);
      int bx2 = cbx - S(10) - bw2;
      Btn(g_mv, bx2, hy, bw2, bh, g_mHover == M_BACK);
      Chevron(g_mv, bx2 + S(16), hy + bh / 2, -1, P_TEXT);
      T(g_mv, bx2 + S(28), hy + bh / 2, bl, 10, P_TEXT, TA_LEFT | TA_VCENTER, FW_SEMIBOLD);
      AddHit(g_mhits, M_BACK, bx2, hy, bw2, bh);
      string gname, gsub;
      GroupTitle(gname, gsub);
      int maxT = bx2 - S(16) - ttx;
      T(g_mv, ttx, hy + bh / 2 - S(8), Fit(g_mv, gname, maxT, 13, FW_BOLD), 13, P_TEXT, TA_LEFT | TA_VCENTER, FW_BOLD);
      T(g_mv, ttx, hy + bh / 2 + S(13), Fit(g_mv, gsub + "  ·  " + ScopeLabel(), maxT, 9), 9, P_MUTED, TA_LEFT | TA_VCENTER);
     }
   else
     {
      MqlDateTime dd;
      TimeToStruct(g_modalDay, dd);
      string dstr = WDAYS[dd.day_of_week] + ", " + MONTHS[dd.mon - 1] + " " + IntegerToString(dd.day) + ", " + IntegerToString(dd.year);
      T(g_mv, ttx, hy + bh / 2, dstr, 14, P_TEXT, TA_LEFT | TA_VCENTER, FW_BOLD);
     }
   if(g_mHover == M_CLOSE)
      FillRR(g_mv, cbx, hy, bh, bh, S(9), A(P_SEG));
   int cc = S(6);
   Line(g_mv, cbx + bh / 2 - cc, hy + bh / 2 - cc, cbx + bh / 2 + cc, hy + bh / 2 + cc, P_MUTED, MathMax(S(2), 2));
   Line(g_mv, cbx + bh / 2 + cc, hy + bh / 2 - cc, cbx + bh / 2 - cc, hy + bh / 2 + cc, P_MUTED, MathMax(S(2), 2));
   AddHit(g_mhits, M_CLOSE, cbx, hy, bh, bh);
   g_mv.FillRectangle(mx + 1, my + S(70), mx + mw - 2, my + S(70), A(P_BORDER));

   //--- summary
   int sy = my + S(90);
   T(g_mv, mx + S(24), sy, Fmt(totV), 24, PnlColor(totV), TA_LEFT | TA_TOP, FW_BOLD);
   string sub = IntegerToString(n) + (n == 1 ? " Trade" : " Trades") + " · " + IntegerToString(wins) + " Win · " +
                IntegerToString(losses) + " Loss";
   if(g_unitR)
      sub += "  ·  " + Money(tot);
   else if(rN > 0)
      sub += "  ·  " + RStr(totR);
   if(g_unitR && rN < n)
      sub += "  ·  " + IntegerToString(n - rN) + " w/o SL";
   T(g_mv, mx + S(24), sy + S(46), sub, 10, P_SUB, TA_LEFT | TA_TOP);

   int msW = S(132), msH = S(66), msG = S(10);
   int msX = mx + mw - S(24) - 4 * msW - 3 * msG;
   if(msX > mx + S(24) + MathMax(TW(g_mv, Fmt(totV), 24, FW_BOLD), TW(g_mv, sub, 10)) + S(20))
     {
      MiniStat(g_mv, msX, sy, msW, msH, "Win Rate", n > 0 ? DoubleToString(100.0 * wins / n, 1) + "%" : "—",
               (n > 0 && wins * 2 >= n) ? P_GREEN : P_RED);
      MiniStat(g_mv, msX + (msW + msG), sy, msW, msH, "Best Trade", n > 0 ? Fmt(best) : "—", PnlColor(best));
      MiniStat(g_mv, msX + 2 * (msW + msG), sy, msW, msH, "Worst Trade", n > 0 ? Fmt(worst) : "—", PnlColor(worst));
      MiniStat(g_mv, msX + 3 * (msW + msG), sy, msW, msH, "Avg. Trade", n > 0 ? Fmt(totV / n) : "—", PnlColor(n > 0 ? totV / n : 0));
     }

   //--- panels
   int py = sy + msH + S(22);
   int pb = my + mh - S(20);
   int ph = pb - py;
   int gap = S(16);
   int symX = mx + S(20);
   int symW = (int)((mw - S(40) - gap) * 0.27);
   int trX = symX + symW + gap;
   int trW = mx + mw - S(20) - trX;
   int rowH = S(40);

   // Symbols
   Card(g_mv, symX, py, symW, ph, S(12), P_CARD, P_BORDER);
   T(g_mv, symX + S(18), py + S(26), "Symbols", 11, P_TEXT, TA_LEFT | TA_VCENTER, FW_BOLD);
   g_mv.FillRectangle(symX + 1, py + S(52), symX + symW - 2, py + S(52), A(P_BORDER));
   string syms[];
   double sv[];
   int    sc[];
   int ns = 0;
   for(int k = 0; k < n; k++)
     {
      string sym = g_trades[idx[k]].symbol;
      int f = -1;
      for(int j = 0; j < ns; j++)
         if(syms[j] == sym) { f = j; break; }
      if(f < 0)
        {
         ArrayResize(syms, ns + 1); ArrayResize(sv, ns + 1); ArrayResize(sc, ns + 1);
         syms[ns] = sym; sv[ns] = 0; sc[ns] = 0; f = ns++;
        }
      sv[f] += Val(g_trades[idx[k]]);
      sc[f]++;
     }
   for(int a = 1; a < ns; a++)
      for(int b = a; b > 0 && syms[b - 1] > syms[b]; b--)
        {
         string ts = syms[b]; syms[b] = syms[b - 1]; syms[b - 1] = ts;
         double tv = sv[b];   sv[b] = sv[b - 1];     sv[b - 1] = tv;
         int    tc = sc[b];   sc[b] = sc[b - 1];     sc[b - 1] = tc;
        }
   int symRows = MathMax((ph - S(52)) / rowH, 1);
   for(int j = 0; j < ns && j < symRows; j++)
     {
      int ry = py + S(52) + j * rowH + rowH / 2;
      T(g_mv, symX + S(18), ry, Fit(g_mv, syms[j], (int)(symW * 0.38), 10, FW_SEMIBOLD), 10, P_TEXT, TA_LEFT | TA_VCENTER, FW_SEMIBOLD);
      T(g_mv, symX + (int)(symW * 0.45), ry, IntegerToString(sc[j]) + (sc[j] == 1 ? " trade" : " trades"), 9, P_MUTED, TA_LEFT | TA_VCENTER);
      T(g_mv, symX + symW - S(18), ry, Fmt(sv[j]), 10, PnlColor(sv[j]), TA_RIGHT | TA_VCENTER, FW_SEMIBOLD);
      if(j < ns - 1)
         g_mv.FillRectangle(symX + S(14), py + S(52) + (j + 1) * rowH, symX + symW - S(14), py + S(52) + (j + 1) * rowH, A(P_BORDER));
     }

   // Trades
   Card(g_mv, trX, py, trW, ph, S(12), P_CARD, P_BORDER);
   T(g_mv, trX + S(18), py + S(26), "Trades", 11, P_TEXT, TA_LEFT | TA_VCENTER, FW_BOLD);
   g_mv.FillRectangle(trX + 1, py + S(52), trX + trW - 2, py + S(52), A(P_BORDER));

   double colF[7] = {0.03, 0.105, 0.235, 0.33, 0.405, 0.53, 0.62};
   if(g_view == V_GROUP)
     {   // wider time column: it shows the date as well
      colF[1] = 0.15; colF[2] = 0.27; colF[3] = 0.355; colF[4] = 0.425; colF[5] = 0.54; colF[6] = 0.62;
     }
   string colN[7] = {"Time", "Symbol", "Type", "Lots", "Profit", "R", "Comment"};
   int hdrY = py + S(52) + S(17);
   for(int c = 0; c < 7; c++)
     {
      int hx = trX + (int)(trW * colF[c]);
      int hx2 = (c < 6) ? trX + (int)(trW * colF[c + 1]) : trX + trW - S(6);
      bool active = (c == g_sortCol), hh = (g_mHover == M_HDR + c);
      if(hh)
         FillRR(g_mv, hx - S(8), hdrY - S(13), hx2 - hx, S(26), S(7), A(P_SEG));
      color hc = (active || hh) ? P_TEXT : P_MUTED;
      T(g_mv, hx, hdrY, colN[c], 9, hc, TA_LEFT | TA_VCENTER, FW_SEMIBOLD);
      if(active)
         SortArrow(g_mv, hx + TW(g_mv, colN[c], 9, FW_SEMIBOLD) + S(10), hdrY, g_sortDesc, P_ACCENT);
      AddHit(g_mhits, M_HDR + c, hx - S(8), hdrY - S(15), hx2 - hx, S(30));
     }
   g_mv.FillRectangle(trX + 1, py + S(86), trX + trW - 2, py + S(86), A(P_BORDER));

   int footH = S(96);
   int rowsTop = py + S(88);
   int rowsBot = py + ph - footH;
   g_vis = MathMax((rowsBot - rowsTop) / rowH, 1);
   int maxOff = MathMax(n - g_vis, 0);
   if(g_off > maxOff) g_off = maxOff;
   if(g_off < 0)      g_off = 0;
   if(n > g_vis)
      T(g_mv, trX + trW - S(18), py + S(26),
        IntegerToString(g_off + 1) + "–" + IntegerToString(MathMin(g_off + g_vis, n)) + " of " + IntegerToString(n),
        9, P_MUTED, TA_RIGHT | TA_VCENTER);
   AddHit(g_mhits, M_ROWS, trX, rowsTop, trW, rowsBot - rowsTop);

   int sbW = (n > g_vis) ? S(14) : 0;
   int cmtX = trX + (int)(trW * colF[6]);
   int cmtW = trX + trW - S(16) - sbW - cmtX;
   for(int r = 0; r < g_vis && g_off + r < n; r++)
     {
      int k = g_off + r;
      TradeRec t = g_trades[idx[k]];
      int top = rowsTop + r * rowH, ry = top + rowH / 2;
      bool sel = (t.ticket == g_selTicket), hov = (g_mHover == M_ROW + k);
      if(sel)
         FillRR(g_mv, trX + S(6), top + S(2), trW - S(12) - sbW, rowH - S(4), S(8), A(P_SEL));
      else if(hov)
         FillRR(g_mv, trX + S(6), top + S(2), trW - S(12) - sbW, rowH - S(4), S(8), A(P_SEG));
      AddHit(g_mhits, M_ROW + k, trX, top, trW - sbW, rowH);

      T(g_mv, trX + (int)(trW * colF[0]), ry, TimeCell(t.closeTime), 10, P_TEXT, TA_LEFT | TA_VCENTER);
      T(g_mv, trX + (int)(trW * colF[1]), ry, Fit(g_mv, t.symbol, (int)(trW * (colF[2] - colF[1])) - S(6), 10, FW_SEMIBOLD),
        10, P_TEXT, TA_LEFT | TA_VCENTER, FW_SEMIBOLD);
      // type pill
      string ty = (t.dir == 0) ? "Buy" : "Sell";
      color  tc = (t.dir == 0) ? P_GREEN : P_RED;
      int pw = TW(g_mv, ty, 9, FW_SEMIBOLD) + S(18), pX = trX + (int)(trW * colF[2]);
      FillRR(g_mv, pX, ry - S(11), pw, S(22), S(11), A(tc, (uchar)(g_dark ? 50 : 30)));
      T(g_mv, pX + pw / 2, ry, ty, 9, tc, TA_CENTER | TA_VCENTER, FW_SEMIBOLD);
      T(g_mv, trX + (int)(trW * colF[3]), ry, DoubleToString(t.lots, 2), 10, P_TEXT, TA_LEFT | TA_VCENTER);
      T(g_mv, trX + (int)(trW * colF[4]), ry, Money(t.profit), 10, PnlColor(t.profit), TA_LEFT | TA_VCENTER, FW_SEMIBOLD);
      T(g_mv, trX + (int)(trW * colF[5]), ry, t.hasR ? RStr(t.r) : "—", 10, t.hasR ? PnlColor(t.r) : P_FADED, TA_LEFT | TA_VCENTER, FW_SEMIBOLD);
      string cmt = (t.comment == "") ? "—" : t.comment;
      T(g_mv, cmtX, ry, Fit(g_mv, cmt, cmtW, 10), 10, t.comment == "" ? P_FADED : P_SUB, TA_LEFT | TA_VCENTER);
     }

   // scrollbar
   g_thumbH = 0;
   if(n > g_vis)
     {
      int trH = g_vis * rowH - S(8);
      int sx = trX + trW - S(12);
      g_trackY = rowsTop + S(4);
      FillRR(g_mv, sx, g_trackY, S(5), trH, S(3), A(P_SEG));
      g_thumbH = MathMax(trH * g_vis / n, S(24));
      g_thumbY = g_trackY + (int)((trH - g_thumbH) * (double)g_off / maxOff);
      FillRR(g_mv, sx, g_thumbY, S(5), g_thumbH, S(3), A(P_TRACK));
      AddHit(g_mhits, M_TRACK, sx - S(6), g_trackY, S(16), trH);
     }

   // detail footer
   int fy = rowsBot;
   g_mv.FillRectangle(trX + 1, fy, trX + trW - 2, fy, A(P_BORDER));
   int sk = -1;
   for(int k = 0; k < n; k++)
      if(g_trades[idx[k]].ticket == g_selTicket) { sk = k; break; }
   if(sk < 0)
      T(g_mv, trX + S(18), fy + footH / 2, "Click a trade to see its full comment and details", 9.5, P_MUTED, TA_LEFT | TA_VCENTER);
   else
     {
      TradeRec t = g_trades[idx[sk]];
      int fx = trX + S(18), fw = trW - S(36);
      string l1 = "#" + IntegerToString((long)t.ticket) + "  ·  Magic " + IntegerToString(t.magic) + "  ·  " +
                  (t.dir == 0 ? "Buy " : "Sell ") + DoubleToString(t.lots, 2) + " " + t.symbol +
                  "  ·  Gross " + Money(t.gross) + "  ·  Fees " + Money(t.fees);
      string l2 = "Open " + (t.openTime > 0 ? TimeToString(t.openTime, TIME_DATE | TIME_MINUTES) : "—") + " @ " + Price(t.openPrice, t.digits) +
                  "   →   Close " + TimeToString(t.closeTime, TIME_DATE | TIME_MINUTES) + " @ " + Price(t.closePrice, t.digits) +
                  "   ·   SL " + Price(t.sl, t.digits) + "   ·   " + (t.hasR ? "1R = " + Money(t.risk, false) : "no SL, R n/a");
      T(g_mv, fx, fy + S(18), Fit(g_mv, l1, fw, 9, FW_SEMIBOLD), 9, P_TEXT, TA_LEFT | TA_VCENTER, FW_SEMIBOLD);
      T(g_mv, fx, fy + S(38), Fit(g_mv, l2, fw, 9), 9, P_SUB, TA_LEFT | TA_VCENTER);
      string lines[];
      int nl = Wrap(g_mv, "Comment: " + (t.comment == "" ? "—" : t.comment), fw, 9.5, lines, 2);
      for(int q = 0; q < nl; q++)
         T(g_mv, fx, fy + S(60) + q * S(18), lines[q], 9.5, P_TEXT, TA_LEFT | TA_VCENTER);
     }

   g_mv.Update(false);
  }

void DrawModal()
  {
   if(!g_mvOn)
      return;
   if(g_view == V_RANK)
      DrawRanking();
   else
      DrawTradeModal();
  }

bool EnsureModal()
  {
   if(!g_mvOn)
     {
      if(!g_mv.CreateBitmapLabel(0, 0, PFX + "mv", 0, 0, g_W, g_H, COLOR_FORMAT_ARGB_NORMALIZE))
         return false;
      ObjectSetInteger(0, PFX + "mv", OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, PFX + "mv", OBJPROP_HIDDEN, true);
      g_mvOn = true;
     }
   ChartSetInteger(0, CHART_MOUSE_SCROLL, false);
   return true;
  }

void OpenModal(datetime day)
  {
   if(!EnsureModal())
      return;
   g_view = V_DAY;
   g_modalDay = day;
   g_off = 0;
   g_selTicket = 0;
   g_mHover = -1;
   DrawModal();
   ChartRedraw();
  }

void OpenRanking(bool reset)
  {
   if(!EnsureModal())
      return;
   g_view = V_RANK;
   if(reset)
      g_rOff = 0;
   g_mHover = -1;
   DrawModal();
   ChartRedraw();
  }

void OpenGroupAt(int pos)
  {
   GroupRec g[];
   int ord[], rank[];
   BuildGroups(g, ord, rank);
   if(pos < 0 || pos >= ArraySize(ord))
      return;
   g_groupKey = g[ord[pos]].key;
   g_view = V_GROUP;
   g_off = 0;
   g_selTicket = 0;
   g_mHover = -1;
   DrawModal();
   ChartRedraw();
  }

// previous / next strategy in ranking order
void GroupStep(int dir)
  {
   GroupRec g[];
   int ord[], rank[];
   BuildGroups(g, ord, rank);
   int ng = ArraySize(ord), pos = -1;
   for(int p = 0; p < ng; p++)
      if(g[ord[p]].key == g_groupKey) { pos = p; break; }
   int np = pos + dir;
   if(pos < 0 || np < 0 || np >= ng)
      return;
   g_groupKey = g[ord[np]].key;
   g_off = 0;
   g_selTicket = 0;
   DrawModal();
   ChartRedraw();
  }

void SetRankOption(bool all, int groupBy)
  {
   g_rankAll = all;
   g_groupBy = groupBy;
   g_rOff = 0;
   GlobalVariableSet(GvKey("rankAll"), g_rankAll ? 1.0 : 0.0);
   GlobalVariableSet(GvKey("groupBy"), g_groupBy);
   DrawModal();
   ChartRedraw();
  }

void SetRankSort(int col)
  {
   if(col == g_rSortCol)
      g_rSortDesc = !g_rSortDesc;
   else
     {
      g_rSortCol = col;
      g_rSortDesc = (col != 1);      // names A-Z, numbers largest first
     }
   g_rOff = 0;
   GlobalVariableSet(GvKey("rSortCol"), g_rSortCol);
   GlobalVariableSet(GvKey("rSortDesc"), g_rSortDesc ? 1.0 : 0.0);
   DrawModal();
   ChartRedraw();
  }

void CloseModal()
  {
   if(g_mvOn)
     {
      g_mv.Destroy();
      g_mvOn = false;
     }
   g_modalDay = 0;
   g_view = 0;
   ArrayResize(g_mhits, 0);
   ApplyChartMode();
   ChartRedraw();
  }

void ScrollTrades(int delta)
  {
   if(!g_mvOn)
      return;
   if(g_view == V_RANK)
      g_rOff += delta;
   else
      g_off += delta;
   DrawModal();
   ChartRedraw();
  }

//+------------------------------------------------------------------+
//| Navigation / redraw                                              |
//+------------------------------------------------------------------+
void GoToMonthOf(datetime t)
  {
   MqlDateTime m;
   TimeToStruct(t, m);
   g_year = m.year;
   g_month = m.mon;
  }

void RedrawAll()
  {
   DrawMain();
   if(g_mvOn)
      DrawModal();
   ChartRedraw();
  }

void ShiftMonth(int d)
  {
   g_month += d;
   while(g_month > 12) { g_month -= 12; g_year++; }
   while(g_month < 1)  { g_month += 12; g_year--; }
   RedrawAll();
  }

void ModalStep(int dir)
  {
   datetime d = AdjacentTradeDay(g_modalDay, dir);
   if(d == 0)
      return;
   g_modalDay = d;
   g_off = 0;
   g_selTicket = 0;
   MqlDateTime a;
   TimeToStruct(d, a);
   if(a.year != g_year || a.mon != g_month)
     {
      GoToMonthOf(d);
      DrawMain();
     }
   DrawModal();
   ChartRedraw();
  }

void SetMini(bool on)
  {
   g_mini = on;
   g_menuOpen = false;
   g_hover = -1;
   if(on)
     {
      datetime today = TodayKey();
      MqlDateTime t;
      TimeToStruct(today, t);
      if(t.year == g_year && t.mon == g_month)
         g_miniStart = WeekStartOf(today);          // this week
      else
        {
         MqlDateTime f;
         ZeroMemory(f);
         f.year = g_year; f.mon = g_month; f.day = 1;
         g_miniStart = WeekStartOf(StructToTime(f)); // first week of the month on screen
        }
     }
   else
      GoToMonthOf(g_miniStart + 3 * 86400);           // open on the month of the week shown
   GlobalVariableSet(GvKey("mini"), on ? 1.0 : 0.0);
   ApplyChartMode();
   RedrawAll();
  }

void MiniWeekStep(int dir)
  {
   g_miniStart += dir * 7 * 86400;
   GoToMonthOf(g_miniStart + 3 * 86400);
   RedrawAll();
  }

bool SyncSize()
  {
   int w = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
   int h = (int)ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS, 0);
   if(w == g_W && h == g_H)
      return false;
   g_W = MathMax(w, 1);
   g_H = MathMax(h, 1);
   if(g_mvOn)
      g_mv.Resize(g_W, g_H);
   return true;
  }

//+------------------------------------------------------------------+
//| Events                                                           |
//+------------------------------------------------------------------+
int OnInit()
  {
   g_scale = MathMax(0.5, TerminalInfoInteger(TERMINAL_SCREEN_DPI) / 96.0 * InpScale);
   g_cur = CurrencySymbol(AccountInfoString(ACCOUNT_CURRENCY));

   g_prevShow   = ChartGetInteger(0, CHART_SHOW);
   g_prevFg     = ChartGetInteger(0, CHART_FOREGROUND);
   g_prevScroll = ChartGetInteger(0, CHART_MOUSE_SCROLL);
   g_prevBg     = ChartGetInteger(0, CHART_COLOR_BACKGROUND);
   g_prevMove   = ChartGetInteger(0, CHART_EVENT_MOUSE_MOVE);

   int theme = (int)InpTheme;
   if(GlobalVariableCheck(GvKey("theme")))
      theme = (int)GlobalVariableGet(GvKey("theme"));
   g_mini = InpStartMinimized;
   if(GlobalVariableCheck(GvKey("mini")))
      g_mini = (GlobalVariableGet(GvKey("mini")) > 0.5);
   g_unitR = InpStartInR;
   if(GlobalVariableCheck(GvKey("unitR")))
      g_unitR = (GlobalVariableGet(GvKey("unitR")) > 0.5);
   ApplyTheme(theme);
   if(GlobalVariableCheck(GvKey("sortCol")))
     {
      g_sortCol  = (int)MathMax(0, MathMin(6, GlobalVariableGet(GvKey("sortCol"))));
      g_sortDesc = (GlobalVariableGet(GvKey("sortDesc")) > 0.5);
     }
   if(GlobalVariableCheck(GvKey("rankAll")))
     {
      g_rankAll   = (GlobalVariableGet(GvKey("rankAll")) > 0.5);
      g_groupBy   = (int)MathMax(0, MathMin(2, GlobalVariableGet(GvKey("groupBy"))));
     }
   if(GlobalVariableCheck(GvKey("rSortCol")))
     {
      g_rSortCol  = (int)MathMax(1, MathMin(6, GlobalVariableGet(GvKey("rSortCol"))));
      g_rSortDesc = (GlobalVariableGet(GvKey("rSortDesc")) > 0.5);
     }

   ApplyChartMode();
   ChartSetInteger(0, CHART_FOREGROUND, false);
   ChartSetInteger(0, CHART_EVENT_MOUSE_WHEEL, true);
   ChartSetInteger(0, CHART_EVENT_MOUSE_MOVE, true);

   g_W = MathMax((int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS), 1);
   g_H = MathMax((int)ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS, 0), 1);
   if(!g_cv.CreateBitmapLabel(0, 0, PFX + "cv", 0, 0, g_W, g_H, COLOR_FORMAT_ARGB_NORMALIZE))
     {
      Print("PnL Calendar: could not create canvas");
      return INIT_FAILED;
     }
   ObjectSetInteger(0, PFX + "cv", OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, PFX + "cv", OBJPROP_HIDDEN, true);
   g_cvW = g_W;
   g_cvH = g_H;

   GoToMonthOf(TodayKey());
   g_miniStart = WeekStartOf(TodayKey());
   g_lastToday = TodayKey();
   LoadHistory();
   RedrawAll();
   EventSetTimer(1);
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   if(g_mvOn)
      g_mv.Destroy();
   g_mvOn = false;
   g_cv.Destroy();
   ObjectsDeleteAll(0, PFX);
   ChartSetInteger(0, CHART_SHOW, g_prevShow);
   ChartSetInteger(0, CHART_FOREGROUND, g_prevFg);
   ChartSetInteger(0, CHART_MOUSE_SCROLL, g_prevScroll);
   ChartSetInteger(0, CHART_COLOR_BACKGROUND, g_prevBg);
   ChartSetInteger(0, CHART_EVENT_MOUSE_MOVE, g_prevMove);
   if(reason == REASON_REMOVE || reason == REASON_PARAMETERS)
     {   // next attach / new inputs start from the input values
      GlobalVariableDel(GvKey("theme"));
      GlobalVariableDel(GvKey("mini"));
      GlobalVariableDel(GvKey("unitR"));
      GlobalVariableDel(GvKey("sortCol"));
      GlobalVariableDel(GvKey("sortDesc"));
      GlobalVariableDel(GvKey("rankAll"));
      GlobalVariableDel(GvKey("groupBy"));
      GlobalVariableDel(GvKey("rSortCol"));
      GlobalVariableDel(GvKey("rSortDesc"));
     }
   ChartRedraw();
  }

void OnTick() { }

void OnTradeTransaction(const MqlTradeTransaction &trans, const MqlTradeRequest &req, const MqlTradeResult &res)
  {
   if(trans.type == TRADE_TRANSACTION_DEAL_ADD)
      g_dirty = true;
  }

void OnTimer()
  {
   datetime today = TodayKey();
   if(g_dirty)
     {
      g_dirty = false;
      LoadHistory();
      RedrawAll();
     }
   else if(today != g_lastToday)
      RedrawAll();
   g_lastToday = today;
  }

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id == CHARTEVENT_CLICK)
     {
      int x = (int)lparam, y = (int)dparam;
      if(g_mvOn)
        {
         int k = HitTest(g_mhits, x, y);
         int page = (g_view == V_RANK) ? g_rVis : g_vis;
         if(k == M_CLOSE)      CloseModal();
         else if(k == M_BACK)  OpenRanking(false);
         else if(k == M_PREV)  { if(g_view == V_GROUP) GroupStep(-1); else ModalStep(-1); }
         else if(k == M_NEXT)  { if(g_view == V_GROUP) GroupStep(+1); else ModalStep(+1); }
         else if(k == M_TRACK) ScrollTrades(y < g_thumbY ? -page : (y > g_thumbY + g_thumbH ? page : 0));
         else if(k >= R_ROW)   OpenGroupAt(k - R_ROW);
         else if(k >= R_SCOPE && k < R_SCOPE + 2) SetRankOption(k - R_SCOPE == 1, g_groupBy);
         else if(k >= R_GRP && k < R_GRP + 3)     SetRankOption(g_rankAll, k - R_GRP);
         else if(k >= R_HDR + 1 && k < R_HDR + 7) SetRankSort(k - R_HDR);
         else if(k >= M_HDR && k < M_HDR + 7)
           {
            SetSort(k - M_HDR);
            DrawModal();
            ChartRedraw();
           }
         else if(k >= M_ROW)
           {
            int idx[];
            ModalTrades(idx);
            int r = k - M_ROW;
            if(r < ArraySize(idx))
              {
               ulong tk = g_trades[idx[r]].ticket;
               g_selTicket = (g_selTicket == tk) ? 0 : tk;
              }
            DrawModal();
            ChartRedraw();
           }
         else if(k < 0)        CloseModal();     // clicked outside the panel
         return;
        }
      int k = HitTest(g_hits, x, y - g_cvY);
      if(g_menuOpen)
        {   // any click closes the theme menu; a theme row also applies that theme
         g_menuOpen = false;
         if(k >= K_TITEM && k < K_TITEM + N_THEMES)
           {
            ApplyTheme(k - K_TITEM);
            GlobalVariableSet(GvKey("theme"), g_theme);
            ApplyChartMode();
           }
         RedrawAll();
         return;
        }
      if(k == K_MINI)  { SetMini(!g_mini); return; }
      if(k == K_PREV)  { if(g_mini) MiniWeekStep(-1); else ShiftMonth(-1); return; }
      if(k == K_NEXT)  { if(g_mini) MiniWeekStep(+1); else ShiftMonth(+1); return; }
      if(k == K_THIS)
        {
         GoToMonthOf(TodayKey());
         g_miniStart = WeekStartOf(TodayKey());
         RedrawAll();
         return;
        }
      if(k == K_RANK)  { OpenRanking(true); return; }
      if(k == K_THEME) { g_menuOpen = true; RedrawAll(); return; }
      if(k == K_USD || k == K_R)
        {
         bool want = (k == K_R);
         if(want != g_unitR)
           {
            g_unitR = want;
            GlobalVariableSet(GvKey("unitR"), g_unitR ? 1.0 : 0.0);
            RedrawAll();
           }
         return;
        }
      if(k >= K_CELL && k < K_CELL + 42 && cellTrades[k - K_CELL] > 0)
         OpenModal(cellDate[k - K_CELL]);
      return;
     }

   if(id == CHARTEVENT_MOUSE_MOVE)
     {
      int x = (int)lparam, y = (int)dparam;
      if(g_mvOn)
        {
         int k = HitTest(g_mhits, x, y);
         if(k == M_BODY || k == M_ROWS || k == M_TRACK || k == R_ROWS)
            k = -1;
         if(k != g_mHover)
           {
            g_mHover = k;
            DrawModal();
            ChartRedraw();
           }
         return;
        }
      int k = HitTest(g_hits, x, y - g_cvY);
      if(k != g_hover)
        {
         g_hover = k;
         DrawMain();
         ChartRedraw();
        }
      return;
     }

   if(id == CHARTEVENT_MOUSE_WHEEL && g_mvOn)
     {
      int x = (int)(short)lparam, y = (int)(short)(lparam >> 16);
      int k = HitTest(g_mhits, x, y);
      if(k == M_ROWS || k == R_ROWS || k == M_TRACK || k >= M_ROW)
         ScrollTrades(dparam > 0 ? -3 : 3);
      return;
     }

   if(id == CHARTEVENT_KEYDOWN)
     {
      if(lparam == 27 && g_menuOpen) { g_menuOpen = false; RedrawAll(); return; }          // Esc closes the theme menu
      if(lparam == 27 && g_mvOn)                                                            // Esc
        {
         if(g_view == V_GROUP) OpenRanking(false); else CloseModal();
         return;
        }
      if(lparam == 37 || lparam == 39)                                                      // Left / Right
        {
         int dir = (lparam == 37) ? -1 : 1;
         if(!g_mvOn)                { if(g_mini) MiniWeekStep(dir); else ShiftMonth(dir); }
         else if(g_view == V_DAY)   ModalStep(dir);
         else if(g_view == V_GROUP) GroupStep(dir);
         else if(!g_rankAll)        ShiftMonth(dir);
         return;
        }
      if(g_mvOn && lparam == 38) { ScrollTrades(-1); return; }                              // Up
      if(g_mvOn && lparam == 40) { ScrollTrades(+1); return; }                              // Down
      return;
     }

   if(id == CHARTEVENT_CHART_CHANGE)
     {
      if(SyncSize())
         RedrawAll();
     }
  }
//+------------------------------------------------------------------+
