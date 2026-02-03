#ifndef __C_RCI_DIR_LIMIT_MQH__
#define __C_RCI_DIR_LIMIT_MQH__

#include "CZZDirection.mqh"
#include "ReversalEvent.mqh"

/**
 * CRCIDirLimit
 * Direction logic with Zone Override (Force UP/DOWN) and Threshold.
 */
class CRCIDirLimit : public CZZDirection {
private:
   double m_threshold;
   double m_upper_level;
   double m_lower_level;
   
   double m_high;
   double m_low;
   int    m_direction; // 1: UP, -1: DOWN
   bool   m_initialized;
   
   ReversalEvent m_reversal_event;

public:
   CRCIDirLimit(double threshold, double upper, double lower)
      : m_threshold(threshold), m_upper_level(upper), m_lower_level(lower),
        m_high(-DBL_MAX), m_low(DBL_MAX), m_direction(0), m_initialized(false) {}

   // Override Update to accept datetime parameter
   int Update(double value, datetime time) {
      m_reversal_event.Reset(); // Clear previous event
      
      if (!m_initialized) {
         m_initialized = true;
         m_high = value;
         m_low = value;
         // Initial direction guess based on value check or neutral
         if (value > m_upper_level) m_direction = 1;
         else if (value < m_lower_level) m_direction = -1;
         else m_direction = 0; // Unknown start
         return m_direction;
      }

      // Zone Override Logic
      if (value >= m_upper_level) {
         m_direction = 1;
         if (value > m_high) m_high = value; // Track absolute peak
         return 1;
      }
      if (value <= m_lower_level) {
         m_direction = -1;
         if (value < m_low) m_low = value; // Track absolute valley
         return -1;
      }

      // Threshold Logic (Neutral Zone)
      if (m_direction == 0) {
         // Initialization phase if started in neutral
         m_direction = (value >= 0) ? 1 : -1;
         m_high = value;
         m_low = value;
         return m_direction;
      }

      if (m_direction == 1) { // Currently UP
         if (value > m_high) {
            m_high = value;
         }
         // Check for reversal: either threshold breach OR exiting upper zone
         if (value < m_high - m_threshold) {
             // Reversal to DOWN
             m_direction = -1;
             m_low = value;
             
             // Record reversal event
             m_reversal_event.occurred = true;
             m_reversal_event.time = time;
             m_reversal_event.value = value;
             m_reversal_event.new_direction = -1;
         }
      } else { // Currently DOWN
         if (value < m_low) {
            m_low = value;
         }
         // Check for reversal: either threshold breach OR exiting lower zone
         if (value > m_low + m_threshold) {
            // Reversal to UP
            m_direction = 1;
            m_high = value;
            
            // Record reversal event
            m_reversal_event.occurred = true;
            m_reversal_event.time = time;
            m_reversal_event.value = value;
            m_reversal_event.new_direction = 1;
         }
      }

      return m_direction;
   }

   // Legacy Update for compatibility (without time)
   virtual int Update(double value) override {
      return Update(value, 0);
   }
   
   virtual int Direction() const override { return m_direction; }
   
   ReversalEvent GetReversalEvent() const { return m_reversal_event; }
   
   virtual void Reset() override {
      m_high = -DBL_MAX;
      m_low = DBL_MAX;
      m_direction = 0;
      m_initialized = false;
      m_reversal_event.Reset();
   }
};

#endif
