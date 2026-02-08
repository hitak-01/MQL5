//+------------------------------------------------------------------+
//|                                   NautilusRCI_Compare_Setup.mq5 |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property version   "1.00"
#property script_show_inputs

input int PERIOD_VAL = 14;

//+------------------------------------------------------------------+
//| Script program start function                                    |
//+------------------------------------------------------------------+
void OnStart()
{
   long chart_id = ChartID();

   // 1. Create handle for Nautilus RCI
   int handle_nau = iCustom(_Symbol, _Period, "nautilus\\TestRCIRealtime", PERIOD_VAL);
   if(handle_nau == INVALID_HANDLE)
   {
      Print("Failed to create Nautilus RCI handle: ", GetLastError());
      return;
   }

   // 2. Create handle for MQLBasic RCI
   int handle_nat = iCustom(_Symbol, _Period, "MQLBasic\\Color_RCI", PERIOD_VAL);
   if(handle_nat == INVALID_HANDLE)
   {
      Print("Failed to create MQLBasic RCI handle: ", GetLastError());
      return;
   }

   // 3. Add to subwindows
   // Subwindow 0 is main chart. 
   // Subwindow -1 means "add a new separate window"
   
   // Add Nautilus RCI to window 1
   if(!ChartIndicatorAdd(chart_id, 1, handle_nau))
   {
      // If window 1 doesn't exist, try adding as new window
      if(!ChartIndicatorAdd(chart_id, -1, handle_nau))
         Print("Failed to add Nautilus RCI: ", GetLastError());
   }
   
   // Add MQLBasic RCI to window 2
   // Find the next available window or add new
   int windows = (int)ChartGetInteger(chart_id, CHART_WINDOWS_TOTAL);
   if(!ChartIndicatorAdd(chart_id, windows, handle_nat))
   {
      if(!ChartIndicatorAdd(chart_id, -1, handle_nat))
         Print("Failed to add MQLBasic RCI: ", GetLastError());
   }

   Print("RCI Comparison Setup Complete: Nautilus (Subwindow 1), MQLBasic (Subwindow 2)");
}
