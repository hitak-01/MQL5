#ifndef __REVERSAL_EVENT_MQH__
#define __REVERSAL_EVENT_MQH__

/**
 * ReversalEvent
 * Captures the moment when direction changes.
 */
struct ReversalEvent {
   bool     occurred;      // True if reversal happened in this update
   datetime time;          // Time of reversal
   double   value;         // RCI value at reversal point
   int      new_direction; // New direction (1: UP, -1: DOWN)
   
   void Reset() {
      occurred = false;
      time = 0;
      value = 0.0;
      new_direction = 0;
   }
};

#endif
