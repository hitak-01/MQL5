//+------------------------------------------------------------------+
//|                                                       Topics.mqh |
//|                                  Copyright 2026, Antigravity AI  |
//+------------------------------------------------------------------+
#ifndef NAUTILUS_TOPICS_MQH
#define NAUTILUS_TOPICS_MQH

//--- Topic Prefix Constants ---
#define TOPIC_DATA_BARS      "data.bars."
#define TOPIC_DATA_TICKS     "data.ticks."
#define TOPIC_DATA_TRADES    "data.trades."
#define TOPIC_DATA_QUOTES    "data.quotes."
#define TOPIC_INTERNAL_REQ   "internal.request.bars"
#define TOPIC_BUNDLE_COMPLETE "bundle.complete."

//--- Topic Builder Functions ---
string TopicBundleComplete(string symbol) { return TOPIC_BUNDLE_COMPLETE + symbol; }
string TopicBars(string symbol, ENUM_TIMEFRAMES tf) {
   ENUM_TIMEFRAMES resolved = (tf == PERIOD_CURRENT) ? _Period : tf;
   return StringFormat("%s%s.%s", TOPIC_DATA_BARS, symbol, EnumToString(resolved));
}

string TopicBarsSpec(string symbol, string spec_str) {
   return StringFormat("%s%s.%s", TOPIC_DATA_BARS, symbol, spec_str);
}

string TopicBarsRequest(string symbol, ENUM_TIMEFRAMES tf, string req_id) {
   ENUM_TIMEFRAMES resolved = (tf == PERIOD_CURRENT) ? _Period : tf;
   return StringFormat("%s%s.%s.req_%s", TOPIC_DATA_BARS, symbol, EnumToString(resolved), req_id);
}

string TopicTicks(string symbol)  { return TOPIC_DATA_TICKS  + symbol; }
string TopicTrades(string symbol) { return TOPIC_DATA_TRADES + symbol; }
string TopicQuotes(string symbol) { return TOPIC_DATA_QUOTES + symbol; }

//--- Topic Match Functions ---
bool IsBarTopic(const string &topic)    { return StringFind(topic, TOPIC_DATA_BARS) == 0;   }
bool IsTickTopic(const string &topic)   { return StringFind(topic, TOPIC_DATA_TICKS) == 0;  }
bool IsTradeTopic(const string &topic)  { return StringFind(topic, TOPIC_DATA_TRADES) == 0; }
bool IsQuoteTopic(const string &topic)  { return StringFind(topic, TOPIC_DATA_QUOTES) == 0; }
bool IsBundleCompleteTopic(const string &topic) { return StringFind(topic, TOPIC_BUNDLE_COMPLETE) == 0; }

#endif // NAUTILUS_TOPICS_MQH
