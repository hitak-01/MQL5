#ifndef __C_RCI_DIR_MQH__
#define __C_RCI_DIR_MQH__

#include "CZZDirection.mqh"

/**
 * CRCIDir
 * Stateful RCI trend identification.
 */
class CRCIDir : public CZZDirection {
private:
   double m_prev_value;
   int    m_direction;
   bool   m_initialized;

public:
   CRCIDir() : m_prev_value(0.0), m_direction(0), m_initialized(false) {}

   virtual int Update(double value) override {
      if (!m_initialized) {
         m_prev_value = value;
         m_initialized = true;
         return m_direction;
      }

      if (value > m_prev_value) m_direction = 1;
      else if (value < m_prev_value) m_direction = -1;

      m_prev_value = value;
      return m_direction;
   }

   virtual int Direction() const override { return m_direction; }
   virtual void Reset() override { m_prev_value = 0.0; m_direction = 0; m_initialized = false; }
};

#endif
