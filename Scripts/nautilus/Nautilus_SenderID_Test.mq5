//+------------------------------------------------------------------+
//|                                     Nautilus_SenderID_Test.mq5   |
//|                                  Copyright 2026, Antigravity AI  |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property version   "1.00"
#property script_show_inputs

#include <Nautilus/core.mqh>
#include <Nautilus/Trader_Backfill.mqh>
#include <Nautilus/DataClient.mqh>

// 1. Define a simple Test Indicator inside the same file
class CTestIndicator : public CIndicator {
private:
   string m_name;
   double m_last_val;
   bool   m_init;
public:
   CTestIndicator(string name) : m_name(name), m_last_val(0), m_init(true) {}
   virtual void reset() override { m_last_val = 0; }
   virtual void handle_bar(const Bar &bar) override {
      m_last_val = bar.close;
      PrintFormat("   [%s] Received Bar Close: %.2f at %s", m_name, bar.close, TimeToString((datetime)(bar.ts_event/1000000000LL)));
   }
   virtual void handle_quote_tick(const MqlTick &tick) override {}
   virtual void handle_trade_tick(const MqlTick &tick) override {}
   virtual bool initialized() const override { return m_init; }
   virtual double value() const override { return m_last_val; }
   virtual string name() const override { return m_name; }
   virtual bool has_inputs() const override { return false; }
};

// 2. Define the Test Actor inside the same file
class CSenderIDTestActor : public Actor {
private:
   CTestIndicator *m_ind_a;
   CTestIndicator *m_ind_b;
   int m_count_a;
   int m_count_b;

public:
   CSenderIDTestActor() : Actor("SenderIDTest") {
      m_ind_a = new CTestIndicator("INDI_A");
      m_ind_b = new CTestIndicator("INDI_B");
      m_count_a = 0;
      m_count_b = 0;
   }
   
   ~CSenderIDTestActor() {
      delete m_ind_a;
      delete m_ind_b;
   }

   virtual void on_start() override {
      Print("Actor: Starting and requesting historical data with different IDs...");
      BarType bt(_Symbol, _Period);
      
      // MUST SUBSCRIBE to receive the published results from DataClient
      subscribe_bars(bt.symbol, (ENUM_TIMEFRAMES)bt.timeframe);
      
      // Request 5 bars for SENDER_A
      request_bars(bt, 5, "SENDER_A");
     
      
      // Request 10 bars for SENDER_B
      request_bars(bt, 10, "SENDER_B");
   }

   // The core of the test: Sort response by sender_id and manual handle_bar
   virtual void on_historical_data(const Bar &bar) override {
      if (sender_id == "SENDER_A") {
         m_count_a++;
         m_ind_a.handle_bar(bar);
      } else if (sender_id == "SENDER_B") {
         m_count_b++;
         m_ind_b.handle_bar(bar);
      } else {
         PrintFormat("Actor: Received unexpected sender_id: '%s'", sender_id);
      }
   }

   void print_summary() {
      PrintFormat("Test Summary: SENDER_A received %d bars, SENDER_B received %d bars", m_count_a, m_count_b);
   }
};

// 3. Script Execution Logic
void OnStart() {
   Print(">>> NAUTILUS SENDER_ID CORRELATION TEST START <<<");
   
   Trader *trader = new Trader();
   DataClient *data_client = new DataClient();
   CSenderIDTestActor *actor = new CSenderIDTestActor();
   
   trader.add_actor(actor);
   trader.start();
   
   // In a script, we need to process messages. 
   // Trader::handle_tick() triggers the internal message processing for the DataClient responses.
   Print("Waiting for data responses...");
   int timeout = 0;
   while(timeout < 50) { // Wait roughly 5 seconds max
      trader.handle_tick();
      Sleep(100);
      timeout++;
   }
   
   actor.print_summary();
   
   // trader.stop(); // Removed as it's not implemented in this version
   
   delete actor;
   delete data_client;
   delete trader;
   
   MessageBus::ReleaseInstance();
   Print(">>> NAUTILUS SENDER_ID CORRELATION TEST END <<<");
}
