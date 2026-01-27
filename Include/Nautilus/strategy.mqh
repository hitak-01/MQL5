//+------------------------------------------------------------------+
//|                                                     strategy.mqh |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property once
#property strict

#include "actor.mqh"
#include "orders.mqh"
#include <Trade\Trade.mqh>

/**
 * CStrategyConfig mirrors Nautilus Trader's StrategyConfig.
 */
class CStrategyConfig {
public:
  string strategy_id;
  string instrument_id;
  long magic;

  CStrategyConfig() : strategy_id(""), instrument_id(""), magic(123456) {}
  virtual ~CStrategyConfig() {}
};

/**
 * CStrategy provides the base class for trading logic.
 * Integrates CActor (Data/Indicators) with MQL5 Trade execution.
 */
class CStrategy : public CActor {
protected:
  CTrade m_trade; // MQL5 Trade object
  string m_symbol;
  long m_magic;

public:
  /**
   * Constructor (Config-based).
   */
  CStrategy(const CStrategyConfig *config)
      : CActor(CheckPointer(config) != POINTER_INVALID ? config.strategy_id
                                                       : "Strategy") {
    if (CheckPointer(config) != POINTER_INVALID) {
      m_symbol = config.instrument_id;
      m_magic = config.magic;
      m_trade.SetExpertMagicNumber(m_magic);
    }
  }

  /**
   * Constructor (Manual).
   */
  CStrategy(string strategy_id, ENUM_TIMEFRAMES timeframe = PERIOD_CURRENT)
      : CActor(strategy_id, timeframe) {
    m_symbol = _Symbol;
    m_magic = 123456;
    m_trade.SetExpertMagicNumber(m_magic);
  }

  /**
   * Nautilus-like order submission.
   */
  virtual void submit_order(double quantity, bool is_buy, double price = 0.0) {
    PrintFormat("[Strategy] %s Attempting %s %.2f (Price: %.5f)", m_symbol, (is_buy ? "BUY" : "SELL"), quantity, price);
    
    double execution_price = price;
    if (execution_price <= 0) {
      execution_price = is_buy ? SymbolInfoDouble(m_symbol, SYMBOL_ASK)
                               : SymbolInfoDouble(m_symbol, SYMBOL_BID);
    }

    if (execution_price <= 0) {
       PrintFormat("[Strategy] %s ERROR: Invalid execution price %.5f", m_symbol, execution_price);
       return;
    }

    bool res = false;
    if (is_buy) {
      res = m_trade.Buy(quantity, m_symbol, execution_price);
    } else {
      res = m_trade.Sell(quantity, m_symbol, execution_price);
    }

    if (res) {
      PrintFormat("[Strategy] %s Order Submitted: %s %.2f at %.5f (Result: %d)", m_symbol,
                  (is_buy ? "BUY" : "SELL"), quantity, m_trade.ResultPrice(), m_trade.ResultRetcode());
    } else {
      PrintFormat("[Strategy] %s Order FAILED: %d (Price: %.5f)", m_symbol,
                  m_trade.ResultRetcode(), execution_price);
    }
  }

  /**
   * Get current position for the symbol.
   * (Simplified for this port)
   */
  virtual double get_position_quantity() {
    if (PositionSelect(m_symbol)) {
      return PositionGetDouble(POSITION_VOLUME);
    }
    return 0.0;
  }

  /**
   * Convenience buy/sell (Nautilus Parity).
   */
  virtual void buy(double quantity) { 
    PrintFormat("!!! CStrategy::buy(%.2f) CALLED !!!", quantity);
    submit_order(quantity, true); 
  }
  virtual void sell(double quantity) { 
    PrintFormat("!!! CStrategy::sell(%.2f) CALLED !!!", quantity);
    submit_order(quantity, false); 
  }

  /**
   * Convenience Limit Orders (Nautilus parity)
   */
  virtual void limit_buy(double quantity, double price) {
    PrintFormat("!!! CStrategy::limit_buy(%.2f, %.5f) CALLED !!!", quantity, price);
    if (m_trade.BuyLimit(quantity, price, m_symbol)) {
       PrintFormat("[Strategy] %s Limit BUY Submitted: %.2f at %.5f (Result: %d)", m_symbol, quantity, price, m_trade.ResultRetcode());
    } else {
       PrintFormat("[Strategy] %s Limit BUY FAILED: %d (Price: %.5f)", m_symbol, m_trade.ResultRetcode(), price);
    }
  }

  virtual void limit_sell(double quantity, double price) {
    PrintFormat("!!! CStrategy::limit_sell(%.2f, %.5f) CALLED !!!", quantity, price);
    if (m_trade.SellLimit(quantity, price, m_symbol)) {
       PrintFormat("[Strategy] %s Limit SELL Submitted: %.2f at %.5f (Result: %d)", m_symbol, quantity, price, m_trade.ResultRetcode());
    } else {
       PrintFormat("[Strategy] %s Limit SELL FAILED: %d (Price: %.5f)", m_symbol, m_trade.ResultRetcode(), price);
    }
  }

  /**
   * Hooks (Nautilus Parity).
   */
  virtual void on_order_filled(const Order *order) {}

  // Base class provides virtual on_bar(const Bar &bar)
};

#define Strategy CStrategy
//+------------------------------------------------------------------+
