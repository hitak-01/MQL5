#ifndef __C_COUNT_WAVE_LOGIC_MQH__
#define __C_COUNT_WAVE_LOGIC_MQH__

#include "../../core.mqh"
#include "../Indicator.mqh"

/**
 * CCountWaveLogic
 * Stateful logic for counting waves based on RCI values.
 * 
 * Logic derived from countwave_indi_cool2:
 * 1. Long RCI defines the "Session" (Up if > 0, Down if < 0).
 * 2. Session start resets the count (to 1 or 2).
 * 3. Within a session, Short RCI crossing zero increments the count.
 */
class CCountWaveLogic : public CIndicator
{
private:
   double   m_prev_short;
   double   m_prev_long;
   
   bool     m_in_session;
   bool     m_is_up_session;
   int      m_count;
   
   bool     m_initialized;
   bool     m_has_inputs;

public:
   CCountWaveLogic() 
      : m_prev_short(EMPTY_VALUE), m_prev_long(EMPTY_VALUE),
        m_in_session(false), m_is_up_session(false), m_count(0),
        m_initialized(false), m_has_inputs(false)
   {
   }

   virtual void reset() override
   {
      m_prev_short = EMPTY_VALUE;
      m_prev_long = EMPTY_VALUE;
      m_in_session = false;
      m_is_up_session = false;
      m_count = 0;
      m_initialized = false;
      m_has_inputs = false;
   }

   // Update with new RCI values
   // Returns the current wave count (Positive for UpTrend, Negative for DownTrend, 0 if no session)
   int Update(double curr_short, double curr_long)
   {
      m_has_inputs = true;
      
      if (!m_initialized) {
         m_prev_short = curr_short;
         m_prev_long = curr_long;
         m_initialized = true;
         return 0;
      }

      bool long_break_up = (m_prev_long < 0 && curr_long >= 0);
      bool long_break_down = (m_prev_long >= 0 && curr_long < 0);
      
      // 1. Check for Session Change (Long RCI Cross)
      if (long_break_up || long_break_down)
      {
         m_in_session = true;
         m_is_up_session = long_break_up; // True if Up, False if Down
         
         // Reset Count based on Short RCI alignment
         if (m_is_up_session) {
            // Up Session
            if (curr_short >= 0) m_count = 1; // Short is also Up -> Count 1
            else m_count = 2;                 // Short is Down -> Count 2 (Correction start?)
         } else {
            // Down Session
            if (curr_short < 0) m_count = 1;  // Short is also Down -> Count 1
            else m_count = 2;                 // Short is Up -> Count 2
         }
      }
      else if (m_in_session) // 2. Within Session, Check for Short RCI Cross
      {
         bool short_cross_up = (m_prev_short < 0 && curr_short >= 0);
         bool short_cross_down = (m_prev_short >= 0 && curr_short < 0);
         
         // "Pro-trend" cross or "Contra-trend" cross -> Increment count
         // Original logic increments on ANY cross within session
         if (short_cross_up || short_cross_down)
         {
            m_count++;
         }
      }
      
      // Update history
      m_prev_short = curr_short;
      m_prev_long = curr_long;
      
      if (!m_in_session) return 0;
      
      // Return signed count
      return m_is_up_session ? m_count : -m_count;
   }

   // Standard CIndicator interface (optional functionality for single value)
   virtual void handle_bar(const Bar &bar) override {} // Not used directly, driven by Update
   virtual void handle_tick(const MqlTick &tick) override {}
   virtual bool has_inputs() const override { return m_has_inputs; }
   virtual bool initialized() const override { return m_initialized; }
   virtual double value() const override { return (double)m_count; } // Just returns magnitude
   virtual string name() const override { return "CountWaveLogic"; }
};

#endif
