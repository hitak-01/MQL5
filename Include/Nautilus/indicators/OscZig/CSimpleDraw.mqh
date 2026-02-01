#ifndef __C_SIMPLE_DRAW_MQH__
#define __C_SIMPLE_DRAW_MQH__

#include "../../core.mqh"
#include "CZZDraw.mqh"

/**
 * CSimpleDraw
 * Time-based peak/trough identification.
 */
class CSimpleDraw : public CObject {
private:
   int      m_prev_direction;
   
   double   m_last_peak_value;
   datetime m_last_peak_time;
   
   double   m_high_candidate;
   datetime m_high_candidate_time;
   
   double   m_low_candidate;
   datetime m_low_candidate_time;

public:
   CSimpleDraw() { Reset(); }

   virtual void Reset() {
      m_prev_direction = 0;
      m_last_peak_value = EMPTY_VALUE;
      m_last_peak_time = 0;
      
      m_high_candidate = -DBL_MAX;
      m_high_candidate_time = 0;
      
      m_low_candidate = DBL_MAX;
      m_low_candidate_time = 0;
   }

   virtual bool Update(double value, int direction, datetime time) {
      bool new_peak = false;

      if (direction == 1) { 
         if (m_prev_direction == -1) {
            // Reversal to Up -> Low confirmed
            m_last_peak_value = m_low_candidate;
            m_last_peak_time = m_low_candidate_time;
            new_peak = true;
            
            // Start new High candidate
            m_high_candidate = value;
            m_high_candidate_time = time;
         } else if (value > m_high_candidate || m_high_candidate_time == 0) {
            m_high_candidate = value;
            m_high_candidate_time = time;
         }
      } else if (direction == -1) {
         if (m_prev_direction == 1) {
            // Reversal to Down -> High confirmed
            m_last_peak_value = m_high_candidate;
            m_last_peak_time = m_high_candidate_time;
            new_peak = true;
            
            // Start new Low candidate
            m_low_candidate = value;
            m_low_candidate_time = time;
         } else if (value < m_low_candidate || m_low_candidate_time == 0) {
            m_low_candidate = value;
            m_low_candidate_time = time;
         }
      }
      
      m_prev_direction = direction;
      return new_peak;
   }

   virtual double   CurrentPeakValue() const { return m_last_peak_value; }
   virtual datetime CurrentPeakTime()  const { return m_last_peak_time; }
};

#endif
