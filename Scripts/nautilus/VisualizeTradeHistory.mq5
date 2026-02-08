//+------------------------------------------------------------------+
//|                                        VisualizeTradeHistory.mq5 |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property version   "11.00"
#property script_show_inputs

#include <nautilus/ChartArrow.mqh>

input string   FileName = "tradehistory/trade_history.csv"; // CSVファイル
input double   PipValue = 0.01;      // JPY=0.01
input bool     FilterBySymbol = true; 
input color    ColorHighlight = C'255,255,100'; 
input color    ColorProfit = clrBlue;
input color    ColorMFE = clrGreen;
input color    ColorMAE = clrRed;

string g_FileTF = "";
CChartArrow g_Arrows; 

void OnStart()
  {
   int handle = FileOpen(FileName, FILE_READ|FILE_CSV|FILE_ANSI, ',');
   if(handle == INVALID_HANDLE) { Print("CSVオープン失敗"); return; }

   ObjectsDeleteAll(0, "Hist_", 0, -1);

   for(int k=0; k<13 && !FileIsEnding(handle); k++) FileReadString(handle);
   for(int k=0; k<13 && !FileIsEnding(handle); k++) {
      string val = FileReadString(handle);
      if(k == 1) g_FileTF = val;
   }
   for(int k=0; k<12 && !FileIsEnding(handle); k++) FileReadString(handle);

   int line_count = 0;
   while(!FileIsEnding(handle))
     {
      string p[12];
      bool valid_line = true;
      for(int i=0; i<12; i++) {
         if(FileIsEnding(handle)) { valid_line = false; break; }
         p[i] = FileReadString(handle);
      }
      
      if(valid_line && p[0] != "" && (p[3] == "BUY" || p[3] == "SELL")) {
         if(FilterBySymbol && StringFind(_Symbol, p[0]) < 0) continue;
         ProcessTradeData(p, ++line_count);
      }
     }
   FileClose(handle);
   g_Arrows.names.Clear();
   ChartRedraw();
  }
//--




void ProcessTradeData(string &p[], int index)
  {
   // 正しいロジック:
   // p[9], p[10] (EntryDate/Time Server) がそのままエントリー時刻
   // 決済時刻 = エントリー時刻 + Duration
   
   datetime t_entry_raw = StringToTime(p[9] + " " + p[10]); 
   double   duration    = StringToDouble(p[8]);            
   
   // 決済時刻を算出 (足し算)
   datetime t_exit_raw = t_entry_raw + (int)(duration * 60);

   int      type    = (p[3] == "BUY") ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   double   dir     = (type == ORDER_TYPE_BUY) ? 1.0 : -1.0;
   double   val_a   = StringToDouble(p[4]); 
   double   val_b   = StringToDouble(p[5]); 
   double   val_c   = StringToDouble(p[6]); 
   double   p_entry = StringToDouble(p[11]);
   double   p_exit  = p_entry + (val_a * PipValue * dir);

   datetime t_entry = SnapToBar(t_entry_raw);
   datetime t_exit  = SnapToBar(t_exit_raw);

   string prefix = "Hist_" + (string)index + "_";
   
   double offset = 4 * PipValue;
   double arrow_p = p_entry - dir * offset;

   // インデックスを丸囲み数字として描画。位置は矢印の根本（さらに外側）
   string circle_num = GetCircledNumber(index);
   DrawIndexLabel(prefix+"IdxLabel", circle_num, t_entry, arrow_p - dir * offset * 3.0, clrOrange);

   // エントリー位置にドットを描画
   DrawDot(prefix+"DotE", t_entry, p_entry, (type == ORDER_TYPE_BUY ? clrBlue : clrRed), "・");

   int arr_code = (type == ORDER_TYPE_BUY) ? 233 : 234;
   // 矢印は位置をずらして描画 (BUYなら下、SELLなら上)
   g_Arrows.Create(prefix+"Arr", t_entry, arrow_p, arr_code, (type == ORDER_TYPE_BUY ? clrBlue : clrRed));
   ObjectSetInteger(0, g_Arrows.m_name, OBJPROP_ANCHOR, ANCHOR_CENTER);

   // イグジットはドットの代わりに「★」を描画
   DrawDot(prefix+"ExitStar", t_exit, p_exit, clrOrange, "★");

   if(ObjectCreate(0, prefix+"Trend", OBJ_TREND, 0, t_entry, p_entry, t_exit, p_exit)) {
      ObjectSetInteger(0, prefix+"Trend", OBJPROP_COLOR, clrPink);
      ObjectSetInteger(0, prefix+"Trend", OBJPROP_STYLE, STYLE_DOT);
      ObjectSetInteger(0, prefix+"Trend", OBJPROP_RAY_RIGHT, false);
   }

   DrawVLine(prefix+"V1", t_entry, clrOrangeRed);
   DrawVLine(prefix+"V2", t_exit, clrGray);

   double gap = 20 * _Point;
   DrawLabel(prefix+"M", "(" + DoubleToString(val_b, 1) + "P)", t_exit, p_exit + gap, ColorMFE);
   DrawLabel(prefix+"P", DoubleToString(val_a, 1) + "P", t_exit, p_exit, ColorProfit);
   DrawLabel(prefix+"A", "(" + DoubleToString(val_c, 1) + "P)", t_exit, p_exit - gap, ColorMAE);
  }
//--

void DrawDot(string name, datetime t, double p, color clr, string symbol="・")
  {
   ObjectCreate(0, name, OBJ_TEXT, 0, t, p);
   ObjectSetString(0, name, OBJPROP_TEXT, symbol);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 14);
   ObjectSetInteger(0, name, OBJPROP_ANCHOR, ANCHOR_CENTER);
  }

void DrawIndexLabel(string name, string txt, datetime t, double p, color clr)
  {
   ObjectCreate(0, name, OBJ_TEXT, 0, t, p);
   ObjectSetString(0, name, OBJPROP_TEXT, txt);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 42);
   ObjectSetInteger(0, name, OBJPROP_ANCHOR, ANCHOR_CENTER);
  }

string GetCircledNumber(int n)
  {
   string circled[] = {"①","②","③","④","⑤","⑥","⑦","⑧","⑨","⑩","⑪","⑫","⑬","⑭","⑮","⑯","⑰","⑱","⑲","⑿"};
   if(n >= 1 && n <= 20) return circled[n-1];
   return (string)n;
  }

datetime SnapToBar(datetime time)
  {
   int shift = iBarShift(_Symbol, _Period, time);
   if(shift < 0) return time;
   return iTime(_Symbol, _Period, shift);
  }

void DrawLabel(string name, string txt, datetime t, double p, color clr)
  {
   ObjectCreate(0, name, OBJ_TEXT, 0, t, p);
   ObjectSetString(0, name, OBJPROP_TEXT, txt);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 9);
   ObjectSetInteger(0, name, OBJPROP_ANCHOR, ANCHOR_LEFT);
   ObjectSetInteger(0, name, OBJPROP_XOFFSET, 12);
  }

void DrawVLine(string name, datetime t, color clr)
  {
   ObjectCreate(0, name, OBJ_VLINE, 0, t, 0);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_STYLE, STYLE_DOT);
  }
