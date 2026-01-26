//+------------------------------------------------------------------+
//|                                           StrategyFactory.mqh    |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property once
#include "strategy.mqh"

/**
 * ImportableStrategyConfig mirrors Nautilus's ImportableStrategyConfig.
 * Used for dynamic strategy instantiation.
 */
class ImportableStrategyConfig
{
public:
   string            strategy_path;
   CStrategyConfig*  config;

   ImportableStrategyConfig(string path, CStrategyConfig* cfg) 
      : strategy_path(path), config(cfg) {}
   
   ~ImportableStrategyConfig() { }
};

/**
 * Interface for strategy creation.
 */
class IStrategyCreator
{
public:
   virtual CStrategy* Create(const CStrategyConfig* config) = 0;
};

/**
 * Registry to hold creators for dynamic lookup.
 */
class CStrategyRegistry
{
private:
   CStrategyRegistry() {}

public:
   static void Register(string name, IStrategyCreator* creator)
   {
      string names[];
      IStrategyCreator* creators[];
      // We use a singleton-like storage for static data in MQL5 headers
      // if we want to avoid out-of-line initialization.
      // But MQL5 static members are actually fine if we define them correctly.
      // Let's use internal static arrays.
      _InternalRegister(name, creator);
   }

   static CStrategy* Create(const ImportableStrategyConfig* import_cfg)
   {
      return _InternalCreate(import_cfg.strategy_path, import_cfg.config);
   }

private:
   static void _InternalRegister(string name, IStrategyCreator* creator)
   {
      static string names[];
      static IStrategyCreator* creators[];
      int size = ArraySize(names);
      ArrayResize(names, size + 1);
      ArrayResize(creators, size + 1);
      names[size] = name;
      creators[size] = creator;
   }

   static CStrategy* _InternalCreate(string path, const CStrategyConfig* config)
   {
      static string names[];
      static IStrategyCreator* creators[];
      for(int i = 0; i < ArraySize(names); i++)
      {
         if(names[i] == path)
         {
            return creators[i].Create(config);
         }
      }
      return NULL;
   }
};

/**
 * Macro for easy registration.
 */
#define REGISTER_STRATEGY(ClassName) \
class ClassName##Creator : public IStrategyCreator \
{ \
public: \
   virtual CStrategy* Create(const CStrategyConfig* config) override \
   { \
      return new ClassName(config); \
   } \
}; \
ClassName##Creator* G_##ClassName##Creator = new ClassName##Creator(); \
class ClassName##Register { \
public: \
   ClassName##Register() { CStrategyRegistry::Register(#ClassName, G_##ClassName##Creator); } \
}; \
ClassName##Register G_##ClassName##Register;

//+------------------------------------------------------------------+
