//+------------------------------------------------------------------+
//|                                                        Deque.mqh |
//|                                  Copyright 2026, Antigravity AI  |
//+------------------------------------------------------------------+
#include <Object.mqh>

/**
 * CDeque is a templated fixed-size circular buffer.
 * It provides the same API for both primitive types (double, int)
 * and pointers (CObject*), ensuring both performance and flexibility.
 */
template<typename T>
class CDeque
{
private:
   T                 m_data[];         // Internal array
   int               m_max_size;       // maxlen
   int               m_idx;            // current write head
   int               m_count;          // current total

public:
   /**
    * Constructor.
    * @param max_size The maximum capacity.
    */
   CDeque(int max_size)
   {
      m_max_size = (max_size > 0) ? max_size : 1;
      m_idx = 0;
      m_count = 0;
      ArrayResize(m_data, m_max_size);
   }

   /**
    * Clears the deque.
    */
   void Clear()
   {
      m_idx = 0;
      m_count = 0;
   }

   /**
    * Adds a new value.
    * @return The outgoing (overwritten) value.
    */
   T Push(T value)
   {
      T outgoing = m_data[m_idx]; // This is the value being replaced
      
      m_data[m_idx] = value;
      m_idx = (m_idx + 1) % m_max_size;
      
      if(m_count < m_max_size) m_count++;
      
      return outgoing;
   }

   /**
    * Access by relative index.
    * @param index 0 is oldest, m_count-1 is newest.
    */
   T At(int index) const
   {
      if(index < 0 || index >= m_count) 
      {
         T null_val = {};
         return null_val;
      }
      
      // index 0 is newest, index m_count-1 is oldest (Timeseries style)
      int r_idx = (m_count - 1) - index;
      
      int start_idx = (m_count < m_max_size) ? 0 : m_idx;
      int abs_idx = (start_idx + r_idx) % m_max_size;
      
      return m_data[abs_idx];
   }
   
   /**
    * Alias for newest value (At(0))
    */
   T First() const { return At(0); }

   /**
    * Alias for oldest value (At(m_count-1))
    */
   T Last() const { return At(m_count - 1); }

   int Total() const { return m_count; }
   bool IsFull() const { return m_count == m_max_size; }
};

/**
 * CDequeObj is a non-templated version specifically for CObject pointers.
 * This prevents common mistakes like forgetting the asterisk.
 */
class CDequeObj : public CDeque<CObject*>
{
public:
   CDequeObj(int max_size) : CDeque<CObject*>(max_size) {}
};
