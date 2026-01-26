//+------------------------------------------------------------------+
//|                                             NautilusSMA_Defs.mqh |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#ifndef NAUTILUS_SMA_DEFS_MQH
#define NAUTILUS_SMA_DEFS_MQH

#property indicator_chart_window
#property indicator_buffers 1
#property indicator_plots   1

#property indicator_label1  "Nautilus Decoupled SMA"
#property indicator_type1   DRAW_LINE
#property indicator_color1  clrDodgerBlue
#property indicator_width1  2

double BufferSMA[]; // Standard MQL5 buffer

#endif // NAUTILUS_SMA_DEFS_MQH
