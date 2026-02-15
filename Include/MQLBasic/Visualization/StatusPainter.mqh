//+------------------------------------------------------------------+
//|                                                StatusPainter.mqh |
//|                                  Copyright 2026, Antigravity AI  |
//+------------------------------------------------------------------+
#ifndef STATUS_PAINTER_MQH
#define STATUS_PAINTER_MQH

#include <Arrays\ArrayString.mqh>

/**
 * CStatusPainter
 * Manages vertical status dot visualization on chart subwindows.
 * Automatically cleans up objects on destruction.
 */
class CStatusPainter
{
private:
   string         m_prefix;
   int            m_window;
   int            m_max_slots;
   CArrayString   m_names;
   
   string         m_font_name;
   int            m_font_size;
   string         m_symbol_text;

public:
   /**
    * Constructor
    * @param prefix            Unique prefix for object names
    * @param max_slots         Total number of vertical positions
    * @param window_id         Chart window index (-1: Auto-Latest, 0: Main, 1+: Subwindows)
    * @param cleanup_orphans   If true, deletes any existing objects with this prefix on start
    */
   CStatusPainter(string prefix, int max_slots, int window_id = -1, bool cleanup_orphans = true)
      : m_prefix(prefix), 
        m_max_slots(max_slots),
        m_font_name("Arial"),
        m_font_size(10),
        m_symbol_text("●")
   {
      // Resolve and LOCK the window ID at birth
      if(window_id < 0)
      {
         m_window = (int)ChartGetInteger(0, CHART_WINDOWS_TOTAL) - 1;
      }
      else
      {
         m_window = window_id;
      }

      if(cleanup_orphans) CleanupOrphanedObjects();
   }

   /**
    * Destructor: Cleans up all objects managed by this session.
    */
   ~CStatusPainter()
   {
      Clear();
   }

   /**
    * Draw a status dot
    * @param slot  Vertical position index (0 to max_slots-1)
    * @param time  Horizontal time coordinate
    * @param col   Color of the dot
    */
   bool Draw(int slot, datetime time, color col)
   {
      if(slot < 0 || slot >= m_max_slots) return false;
      if(time <= 0) return false;

      // Unique name including timestamp to keep history
      string name = StringFormat("%s-%d-%lld", m_prefix, slot, (long)time);

      // --- CRITICAL OPTIMIZATION: If already exists, do absolutely nothing ---
      if(ObjectFind(0, name) >= 0) return true;

      // Calculate vertical position (0.0 to 1.0 logic)
      double gap = 1.0 / (m_max_slots + 1);
      double y_pos = (m_max_slots - slot) * gap;

      if(!ObjectCreate(0, name, OBJ_TEXT, m_window, time, y_pos))
      {
         return false;
      }
      m_names.Add(name);

      // Set initial properties (only called once per object)
      ObjectSetInteger(0, name, OBJPROP_COLOR, col);
      ObjectSetString(0, name, OBJPROP_TEXT, m_symbol_text);
      ObjectSetString(0, name, OBJPROP_FONT, m_font_name);
      ObjectSetInteger(0, name, OBJPROP_FONTSIZE, m_font_size);
      ObjectSetInteger(0, name, OBJPROP_ANCHOR, ANCHOR_CENTER);
      ObjectSetInteger(0, name, OBJPROP_BACK, false);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_SELECTED, false);
      ObjectSetInteger(0, name, OBJPROP_HIDDEN, true); // Hide from object list to stay clean
      
      return true;
   }

   /**
    * Force cleanup of any objects on the chart that match our prefix.
    * This is useful to clear data from previous crashed runs.
    */
   void CleanupOrphanedObjects()
   {
      int total = ObjectsTotal(0);
      for(int i = total - 1; i >= 0; i--)
      {
         string name = ObjectName(0, i);
         if(StringFind(name, m_prefix) == 0)
         {
            ObjectDelete(0, name);
         }
      }
   }

   /**
    * Delete objects created in current session.
    */
   void Clear()
   {
      for(int i = m_names.Total() - 1; i >= 0; i--)
      {
         string name = m_names.At(i);
         ObjectDelete(0, name);
      }
      m_names.Clear();
   }
};

#endif
