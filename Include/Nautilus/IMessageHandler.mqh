//+------------------------------------------------------------------+
//|                                           IMessageHandler.mqh    |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#include <Object.mqh>

/**
 * Message Structure
 */
struct Message {
  string sender_id;
  long timestamp;
  string topic;
  double value;
  CObject *data;
  bool historical;
};

/**
 * Interface Message Handler
 */
class IMessageHandler : public CObject {
public:
  virtual void on_message(const Message &msg) = 0;
};
