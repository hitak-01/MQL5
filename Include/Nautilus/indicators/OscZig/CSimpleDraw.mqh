#ifndef __C_SIMPLE_DRAW_MQH__
#define __C_SIMPLE_DRAW_MQH__

#include "../../core.mqh"
#include "CZZDraw.mqh"

/**
 * CSimpleDraw
 * Simple offset-based peak/trough identification.
 */
class CSimpleDraw : public CObject {
private:
   int    m_prev_direction;
   double m_last_peak_value;
   int    m_bars_since_peak;
   
   double m_high_candidate;
   int    m_high_candidate_offset;
   double m_low_candidate;
   int    m_low_candidate_offset;

public:
   CSimpleDraw() { Reset(); }

   virtual void Reset() {
      m_prev_direction = 0;
      m_last_peak_value = EMPTY_VALUE;
      m_bars_since_peak = 0;
      m_high_candidate = -200.0;
      m_high_candidate_offset = 0;
      m_low_candidate = 200.0;
      m_low_candidate_offset = 0;
   }

   virtual bool Update(double value, int direction) {
      bool new_peak = false;
      m_bars_since_peak++;

      if (direction == 1) { 
         if (m_prev_direction == -1) {
            m_last_peak_value = m_low_candidate;
            m_bars_since_peak = m_low_candidate_offset;
            new_peak = true;
            m_high_candidate = value;
            m_high_candidate_offset = 0;
         } else if (value > m_high_candidate) {
            m_high_candidate = value;
            m_high_candidate_offset = 0;
         } else {
            m_high_candidate_offset++;
         }
         m_low_candidate_offset++;
      } else if (direction == -1) {
         if (m_prev_direction == 1) {
            m_last_peak_value = m_high_candidate;
            m_bars_since_peak = m_high_candidate_offset;
            new_peak = true;
            m_low_candidate = value;
            m_low_candidate_offset = 0;
         } else if (value < m_low_candidate) {
            m_low_candidate = value;
            m_low_candidate_offset = 0;
         } else {
            m_low_candidate_offset++;
         }
         m_high_candidate_offset++;
      }
      
      m_prev_direction = direction;
      return new_peak;
   }

   virtual double CurrentPeakValue() const { return m_last_peak_value; }
   virtual int CurrentPeakOffset() const { return m_bars_since_peak; }
};

#endif
