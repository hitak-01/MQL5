//+------------------------------------------------------------------+
//|                                           EMACrossStrategy.mqh    |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#include "StrategyFactory.mqh"
#include "Indicators/EMA.mqh"

/**
 * EMACrossStrategyConfig mirrors the Nautilus example config.
 */
class CEMACrossStrategyConfig : public CStrategyConfig
{
public:
   int               fast_period;
   int               slow_period;
   double            quantity;
   
   CEMACrossStrategyConfig() : fast_period(12), slow_period(26), quantity(0.1) {}
};

/**
 * EMACrossStrategy implementation with Nautilus Parity.
 */
class CEMACrossStrategy : public CStrategy
{
private:
   CEMA*             m_fast_ema;
   CEMA*             m_slow_ma; // Intentional typo or MA type variation tracking Nautilus EMA examples
   double            m_quantity;

public:
   CEMACrossStrategy(const CStrategyConfig* config) : CStrategy(config)
   {
      CEMACrossStrategyConfig* cfg = (CEMACrossStrategyConfig*)config;
      m_fast_ema = new CEMA(cfg.fast_period);
      m_slow_ma = new CEMA(cfg.slow_period);
      m_quantity = cfg.quantity;

      // Register indicators for bars
      BarType bt(m_symbol, _Period);
      register_indicator_for_bars(bt, m_fast_ema);
      register_indicator_for_bars(bt, m_slow_ma);
   }

   ~CEMACrossStrategy()
   {
      delete m_fast_ema;
      delete m_slow_ma;
   }

   /**
    * Reset logic (Nautilus Trader Parity).
    */
   virtual void on_reset() override
   {
      // 1. Mandatory: Call base to reset indicators
      CActor::on_reset();
      
      // 2. Optional: Reset custom strategy state
      // m_my_custom_flag = false;
      PrintFormat("[Strategy] %s Resetting state...", m_symbol);
   }

   /**
    * Lifecycle Start (Nautilus Trader Parity).
    */
   virtual void on_start() override
   {
      // Warm up indicators with 100 historical bars
      BarType bt(m_symbol, _Period);
      request_bars(bt, 100);
      
      PrintFormat("[Strategy] %s Started and Warmed Up.", m_symbol);
   }

   /**
    * Nautilus on_bar handler.
    */
   virtual void on_bar(const Bar &bar) override
   {
      if(!m_fast_ema.initialized() || !m_slow_ma.initialized()) return;

      double pos = get_position_quantity();
      
      // Fast crosses above Slow -> BUY
      if(m_fast_ema.value() > m_slow_ma.value() && pos <= 0)
      {
         submit_order(m_quantity, true);
      }
      // Fast crosses below Slow -> SELL
      else if(m_fast_ema.value() < m_slow_ma.value() && pos >= 0)
      {
         submit_order(m_quantity, false);
      }
   }

   /**
    * Strategy also gets ticks (bid/ask) every time.
    */
   virtual void on_quote_tick(const MqlTick &tick) override
   {
      // Optional: Manage exit or partial fills here
   }
};

// Register the strategy with the factory
REGISTER_STRATEGY(CEMACrossStrategy)

//+------------------------------------------------------------------+
