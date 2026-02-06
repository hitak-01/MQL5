#ifndef __C_COUNT_WAVE_LOGIC_MQH__
#define __C_COUNT_WAVE_LOGIC_MQH__

#include "../../core.mqh"
#include "../Indicator.mqh"
#include "../OscZig/CRCIBarOnly.mqh"

/**
 * CCountWaveLogic
 * Clean handle_bar-based CountWave indicator.
 * Owns RCI indicators internally (MACD pattern).
 * 
 * Logic:
 * 1. Long RCI defines the "Session" (Up if > 0, Down if < 0).
 * 2. Session start resets the count (to 1 or 2).
 * 3. Within a session, Short RCI crossing zero increments the count.
 */
class CCountWaveLogic : public CIndicator
{
private:
   // Owned child indicators
   CRCIBarOnly*  m_rci_short;
   CRCIBarOnly*  m_rci_long;
   
   // Previous values for cross detection
   double        m_prev_short;
   double        m_prev_long;
   
   // Session state
   bool          m_in_session;
   bool          m_is_up_session;
   int           m_count;
   
   // Indicator state
   bool          m_initialized;
   bool          m_has_inputs;

public:
   /**
    * Constructor - owns RCI indicators
    */
   CCountWaveLogic(int short_period, int long_period)
      : m_prev_short(EMPTY_VALUE), m_prev_long(EMPTY_VALUE),
        m_in_session(false), m_is_up_session(false), m_count(0),
        m_initialized(false), m_has_inputs(false)
   {
      m_rci_short = new CRCIBarOnly(short_period);
      m_rci_long  = new CRCIBarOnly(long_period);
   }

   /**
    * Destructor
    */
   ~CCountWaveLogic()
   {
      if(CheckPointer(m_rci_short) == POINTER_DYNAMIC) delete m_rci_short;
      if(CheckPointer(m_rci_long) == POINTER_DYNAMIC)  delete m_rci_long;
   }

   /**
    * Reset all state
    */
   virtual void reset() override
   {
      m_rci_short.reset();
      m_rci_long.reset();
      m_prev_short = EMPTY_VALUE;
      m_prev_long = EMPTY_VALUE;
      m_in_session = false;
      m_is_up_session = false;
      m_count = 0;
      m_initialized = false;
      m_has_inputs = false;
   }

   /**
    * Main handler - updates RCI and calculates wave count
    */
   virtual void handle_bar(const Bar &bar) override
   {
      // 1. Update child indicators
      m_rci_short.handle_bar(bar);
      m_rci_long.handle_bar(bar);
      
      m_has_inputs = true;
      
      // 2. Wait for children to initialize
      if (!m_rci_short.initialized() || !m_rci_long.initialized())
         return;
      
      // 3. Calculate wave logic
      _calculate();
   }

   virtual void handle_tick(const MqlTick &tick) override
   {
      // Not used - bar-only indicator
   }

private:
   /**
    * Wave counting logic
    */
   void _calculate()
   {
      double curr_short = m_rci_short.value();
      double curr_long  = m_rci_long.value();
      
      // First valid calculation
      if (m_prev_short == EMPTY_VALUE)
      {
         m_prev_short = curr_short;
         m_prev_long  = curr_long;
         m_initialized = true;
         return;
      }
      
      // Cross detection
      bool long_break_up   = (m_prev_long < 0 && curr_long >= 0);
      bool long_break_down = (m_prev_long >= 0 && curr_long < 0);
      
      // 1. Session change (Long RCI cross)
      if (long_break_up || long_break_down)
      {
         m_in_session = true;
         m_is_up_session = long_break_up;
         
         // Reset count based on Short RCI alignment
         if (m_is_up_session)
            m_count = (curr_short >= 0) ? 1 : 2;
         else
            m_count = (curr_short < 0) ? 1 : 2;
      }
      else if (m_in_session)
      {
         // 2. Within session, check Short RCI cross
         bool short_cross_up   = (m_prev_short < 0 && curr_short >= 0);
         bool short_cross_down = (m_prev_short >= 0 && curr_short < 0);
         
         if (short_cross_up || short_cross_down)
            m_count++;
      }
      
      // Update history
      m_prev_short = curr_short;
      m_prev_long  = curr_long;
   }

public:
   // --- Accessors ---
   
   /**
    * Returns signed wave count (+ for UpTrend, - for DownTrend, 0 if no session)
    */
   int wave_count() const
   {
      if (!m_in_session) return 0;
      return m_is_up_session ? m_count : -m_count;
   }
   
   bool is_up_session() const { return m_is_up_session; }
   bool in_session() const { return m_in_session; }
   int  count() const { return m_count; }
   
   // --- CIndicator interface ---
   virtual bool   has_inputs() const override { return m_has_inputs; }
   virtual bool   initialized() const override { return m_initialized; }
   virtual double value() const override { return (double)wave_count(); }
   virtual string name() const override { return "CountWaveLogic"; }
};

#endif
