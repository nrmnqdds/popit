#property copyright "Popit"
#define POPIT_VERSION_MAJOR "1" // x-release-please-major
#define POPIT_VERSION_MINOR "0" // x-release-please-minor
#property version POPIT_VERSION_MAJOR "." POPIT_VERSION_MINOR
#property description "Popit v1.0.0" // x-release-please-version
#property description "Account-currency TP/SL estimates for open positions."
#ifndef POPIT_PANEL_TEST
#property indicator_chart_window
#property indicator_plots 0
#property indicator_buffers 0
#endif

#include "PopitCore.mqh"

enum ENUM_POPIT_SCOPE
{
   POPIT_ACCOUNT=0,       // All account positions
   POPIT_CHART_SYMBOL=1   // Current chart symbol only
};

input ENUM_POPIT_SCOPE InpScope=POPIT_ACCOUNT;
input bool InpFilterMagic=false;       // Only include the magic number below
input long InpMagicNumber=0;
input int InpLeft=16;                  // Panel distance from left (pixels)
input int InpBottom=28;                // Panel distance from bottom (pixels)
input int InpRefreshSeconds=1;
input color InpBackground=C'20,26,36';
input color InpText=C'225,232,242';
input color InpPositive=C'91,219,165';
input color InpNegative=C'255,121,132';

struct FxPair
{
   string symbol;
   string base;
   string quote;
};
FxPair g_fx[];
string g_prefix="";
string g_owned_objects[];
int g_digits=2;
bool g_collapsed=false;
const int PANEL_WIDTH=340;
const int PANEL_HEIGHT=224;
int g_panel_height=PANEL_HEIGHT;

string StateObjectName()
{
   // Keep persistence outside the namespace deleted when hiding the panel.
   return "PopitState_"+g_prefix;
}

bool ValidPanelPrefix()
{
   const int length=StringLen(g_prefix);
   if(length<8 || StringFind(g_prefix,"Popit_")!=0 || StringSubstr(g_prefix,length-1)!="_") return false;
   for(int i=6;i<length-1;i++)
   {
      const ushort ch=StringGetCharacter(g_prefix,i);
      if(ch<'0' || ch>'9') return false;
   }
   return true;
}

bool OwnsObject(const string name)
{
   if(!ValidPanelPrefix()) return false;
   if(name!=StateObjectName() && StringFind(name,g_prefix)!=0) return false;
   for(int i=0;i<ArraySize(g_owned_objects);i++)
      if(g_owned_objects[i]==name) return true;
   return false;
}

void DeleteOwnedObject(const string name)
{
   if(OwnsObject(name)) ObjectDelete(0,name);
}

void DeletePanelObjects()
{
   if(!ValidPanelPrefix())
   {
      Print("Popit: refused cleanup because the instance prefix is invalid.");
      return;
   }
   for(int i=ArraySize(g_owned_objects)-1;i>=0;i--)
   {
      const string name=g_owned_objects[i];
      if(name!=StateObjectName()) DeleteOwnedObject(name);
   }
}

// Match a saved chart-change state to this instance's inputs. Chart objects
// survive indicator reloads; ordinary indicator globals do not.
string PanelSettings()
{
   return StringFormat("%d|%d|%I64d|%d|%d|%d|%u|%u|%u|%u",
                       (int)InpScope,(int)InpFilterMagic,InpMagicNumber,
                       InpLeft,InpBottom,InpRefreshSeconds,
                       (uint)InpBackground,(uint)InpText,(uint)InpPositive,(uint)InpNegative);
}

bool RestorePanelState()
{
   g_prefix="";
   const string settings=PanelSettings();
   const int total=ObjectsTotal(0,0,OBJ_LABEL);
   for(int i=0;i<total;i++)
   {
      const string name=ObjectName(0,i,0,OBJ_LABEL);
      if(StringFind(name,"PopitState_Popit_")!=0) continue;
      if(ObjectGetString(0,name,OBJPROP_TOOLTIP)!="restore:"+settings) continue;
      g_prefix=StringSubstr(name,StringLen("PopitState_"));
      if(!ValidPanelPrefix()) { g_prefix=""; continue; }
      g_collapsed=(ObjectGetString(0,name,OBJPROP_TEXT)=="1");
      // Adopt only this saved marker, never arbitrary pre-existing drawings.
      ArrayResize(g_owned_objects,1);
      g_owned_objects[0]=name;
      break;
   }
   if(StringLen(g_prefix)==0)
   {
      int instance=0;
      do { g_prefix="Popit_"+IntegerToString(instance++)+"_"; }
      while(NamespaceInUse());
   }
   // Reserve the namespace even when this instance starts collapsed.
   const string state=StateObjectName();
   if(!EnsureObject(state,OBJ_LABEL)) return false;
   StyleObject(state);
   ObjectSetInteger(0,state,OBJPROP_TIMEFRAMES,OBJ_NO_PERIODS);
   ObjectSetString(0,state,OBJPROP_TEXT,"");
   ObjectSetString(0,state,OBJPROP_TOOLTIP,"active:"+settings);
   return true;
}

bool NamespaceInUse()
{
   if(ObjectFind(0,StateObjectName())>=0) return true;
   const int total=ObjectsTotal(0,-1,-1);
   for(int i=0;i<total;i++)
      if(StringFind(ObjectName(0,i,-1,-1),g_prefix)==0) return true;
   return false;
}

// Discover by currency metadata, so broker suffixes/prefixes work too.
void DiscoverFx()
{
   ArrayResize(g_fx,0);
   const int total=SymbolsTotal(false);
   for(int i=0;i<total;i++)
   {
      const string symbol=SymbolName(i,false);
      const ENUM_SYMBOL_CALC_MODE mode=(ENUM_SYMBOL_CALC_MODE)SymbolInfoInteger(symbol,SYMBOL_TRADE_CALC_MODE);
      if(mode!=SYMBOL_CALC_MODE_FOREX && mode!=SYMBOL_CALC_MODE_FOREX_NO_LEVERAGE) continue;
      const string base=SymbolInfoString(symbol,SYMBOL_CURRENCY_BASE);
      const string quote=SymbolInfoString(symbol,SYMBOL_CURRENCY_PROFIT);
      if(base=="" || quote=="" || base==quote) continue;
      const int n=ArraySize(g_fx);
      ArrayResize(g_fx,n+1,128);
      g_fx[n].symbol=symbol;
      g_fx[n].base=base;
      g_fx[n].quote=quote;
   }
}

bool ConvertDirect(const double amount,const string from,const string to,double &result)
{
   if(from==to) { result=amount; return true; }
   for(int i=0;i<ArraySize(g_fx);i++)
   {
      const bool direct=(g_fx[i].base==from && g_fx[i].quote==to);
      const bool inverse=(g_fx[i].base==to && g_fx[i].quote==from);
      if(!direct && !inverse) continue;
      if(!SymbolSelect(g_fx[i].symbol,true)) continue;
      MqlTick tick={};
      if(!SymbolInfoTick(g_fx[i].symbol,tick) || tick.time==0 || tick.bid<=0.0 || tick.ask<=0.0) continue;
      result=PopitConvertLeg(amount,direct,tick.bid,tick.ask);
      if(MathIsValidNumber(result)) return true;
   }
   return false;
}

bool ConvertCurrency(const double amount,const string from,const string to,double &result)
{
   if(from=="" || to=="") return false;
   if(amount==0.0) { result=0.0; return true; }
   if(ConvertDirect(amount,from,to,result)) return true;
   // Common two-leg routes; no invented rates for broker-specific cent currencies.
   string bridges[]={"USD","EUR","GBP","JPY","CHF","AUD","CAD","NZD","SGD","HKD"};
   for(int i=0;i<ArraySize(bridges);i++)
   {
      if(bridges[i]==from || bridges[i]==to) continue;
      double intermediate=0.0;
      if(ConvertDirect(amount,from,bridges[i],intermediate) &&
         ConvertDirect(intermediate,bridges[i],to,result)) return true;
   }
   return false;
}

bool ProfitAt(const string symbol,const bool buy,const double lots,
              const double entry,const double target,const string account_currency,double &result)
{
   const ENUM_SYMBOL_CALC_MODE mode=(ENUM_SYMBOL_CALC_MODE)SymbolInfoInteger(symbol,SYMBOL_TRADE_CALC_MODE);
   double raw=0.0;
   const bool futures=(mode==SYMBOL_CALC_MODE_FUTURES || mode==SYMBOL_CALC_MODE_EXCH_FUTURES ||
                       mode==SYMBOL_CALC_MODE_EXCH_FUTURES_FORTS);
   const bool gain=((target-entry)*(buy ? 1.0 : -1.0)>=0.0);
   // Futures tick values are already in deposit currency; never convert them twice.
   const double tick_value=SymbolInfoDouble(symbol,gain ? SYMBOL_TRADE_TICK_VALUE_PROFIT : SYMBOL_TRADE_TICK_VALUE_LOSS);
   if(!PopitRawProfit(mode,buy,lots,entry,target,
                     SymbolInfoDouble(symbol,SYMBOL_TRADE_CONTRACT_SIZE),
                     SymbolInfoDouble(symbol,SYMBOL_TRADE_TICK_SIZE),
                     tick_value,raw)) return false;
   if(futures) { result=raw; return true; }
   return ConvertCurrency(raw,SymbolInfoString(symbol,SYMBOL_CURRENCY_PROFIT),account_currency,result);
}

bool EnsureObject(const string name,const ENUM_OBJECT type)
{
   if(!ValidPanelPrefix() || (name!=StateObjectName() && StringFind(name,g_prefix)!=0)) return false;
   const bool owned=OwnsObject(name);
   if(ObjectFind(0,name)>=0) return owned;
   if(ObjectCreate(0,name,type,0,0,0))
   {
      if(!owned)
      {
         const int n=ArraySize(g_owned_objects);
         ArrayResize(g_owned_objects,n+1);
         g_owned_objects[n]=name;
      }
      return true;
   }
   PrintFormat("Popit: cannot create panel object %s (error %d)",name,GetLastError());
   return false;
}

void StyleObject(const string name)
{
   ObjectSetInteger(0,name,OBJPROP_CORNER,CORNER_LEFT_LOWER);
   ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,name,OBJPROP_SELECTED,false);
   ObjectSetInteger(0,name,OBJPROP_HIDDEN,true);
   ObjectSetInteger(0,name,OBJPROP_BACK,false);
   ObjectSetInteger(0,name,OBJPROP_TIMEFRAMES,OBJ_ALL_PERIODS);
}

bool Text(const string id,const string text,const int top,const color ink,
          const bool right=false,const int size=10)
{
   if(!ValidPanelPrefix()) return false;
   const string name=g_prefix+id;
   if(!EnsureObject(name,OBJ_LABEL)) return false;
   StyleObject(name);
   ObjectSetInteger(0,name,OBJPROP_ANCHOR,right ? ANCHOR_RIGHT_UPPER : ANCHOR_LEFT_UPPER);
   ObjectSetInteger(0,name,OBJPROP_XDISTANCE,InpLeft+(right ? PANEL_WIDTH-16 : 16));
   ObjectSetInteger(0,name,OBJPROP_YDISTANCE,InpBottom+g_panel_height-top);
   ObjectSetInteger(0,name,OBJPROP_FONTSIZE,size);
   ObjectSetInteger(0,name,OBJPROP_COLOR,ink);
   ObjectSetString(0,name,OBJPROP_FONT,"Consolas");
   ObjectSetString(0,name,OBJPROP_TEXT,text);
   return true;
}

void Row(const string id,const string title,const string value,const int top,const color ink)
{
   Text(id+"_title",title,top,InpText);
   Text(id+"_value",value,top,ink,true);
}

string Money(const double amount,const string currency)
{
   // Avoid displaying a negative zero after rounding.
   const double rounded=NormalizeDouble(amount,g_digits);
   return (rounded>0.0 ? "+" : "")+DoubleToString(rounded,g_digits)+" "+currency;
}

string Percent(const double amount,const double balance)
{
   if(balance<=0.0 || !MathIsValidNumber(balance)) return "N/A";
   return DoubleToString(100.0*MathMax(0.0,amount)/balance,2)+"%";
}

void DrawToggle()
{
   if(!ValidPanelPrefix()) return;
   const string name=g_prefix+"toggle";
   if(!EnsureObject(name,OBJ_BUTTON)) return;
   StyleObject(name);
   ObjectSetInteger(0,name,OBJPROP_XDISTANCE,InpLeft+(g_collapsed ? 0 : PANEL_WIDTH-38));
   ObjectSetInteger(0,name,OBJPROP_YDISTANCE,InpBottom+(g_collapsed ? 28 : g_panel_height-12));
   ObjectSetInteger(0,name,OBJPROP_XSIZE,g_collapsed ? 84 : 24);
   ObjectSetInteger(0,name,OBJPROP_YSIZE,g_collapsed ? 28 : 22);
   ObjectSetInteger(0,name,OBJPROP_FONTSIZE,10);
   ObjectSetInteger(0,name,OBJPROP_COLOR,InpText);
   ObjectSetInteger(0,name,OBJPROP_BGCOLOR,InpBackground);
   ObjectSetInteger(0,name,OBJPROP_BORDER_COLOR,C'51,63,80');
   ObjectSetInteger(0,name,OBJPROP_ZORDER,10);
   ObjectSetInteger(0,name,OBJPROP_STATE,false);
   ObjectSetString(0,name,OBJPROP_FONT,"Consolas");
   ObjectSetString(0,name,OBJPROP_TEXT,g_collapsed ? "POPIT" : "-");
   ObjectSetString(0,name,OBJPROP_TOOLTIP,g_collapsed ? "Show POPIT" : "Hide POPIT");
}

void HidePanel()
{
   // Remove only objects this instance created before drawing the reopen button.
   // The separate state object keeps this instance's namespace reserved.
   DeletePanelObjects();
   DrawToggle();
   ChartRedraw(0);
}

void RefreshPanel()
{
   if(g_collapsed || !ValidPanelPrefix()) return;
   const string currency=AccountInfoString(ACCOUNT_CURRENCY);
   g_digits=(int)AccountInfoInteger(ACCOUNT_CURRENCY_DIGITS);
   if(g_digits<0 || g_digits>8) g_digits=2;
   const double balance=AccountInfoDouble(ACCOUNT_BALANCE);
   int positions=0,tp_count=0,sl_count=0,paired=0,tp_failed=0,sl_failed=0,paired_failed=0;
   double tp_total=0.0,sl_total=0.0,paired_tp=0.0,paired_sl=0.0;
   const int total=PositionsTotal();
   for(int i=0;i<total;i++)
   {
      if(PositionGetTicket(i)==0) continue; // Select by ticket: includes every hedging position.
      const string symbol=PositionGetString(POSITION_SYMBOL);
      if(InpScope==POPIT_CHART_SYMBOL && symbol!=_Symbol) continue;
      if(InpFilterMagic && PositionGetInteger(POSITION_MAGIC)!=InpMagicNumber) continue;
      positions++;
      const double tp=PositionGetDouble(POSITION_TP);
      const double sl=PositionGetDouble(POSITION_SL);
      const bool has_tp=(tp!=0.0),has_sl=(sl!=0.0);
      if(!has_tp && !has_sl) continue;
      const bool buy=(PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY);
      const double lots=PositionGetDouble(POSITION_VOLUME);
      const double entry=PositionGetDouble(POSITION_PRICE_OPEN);
      double tp_pl=0.0,sl_pl=0.0;
      bool tp_ok=false,sl_ok=false;
      if(has_tp)
      {
         tp_count++;
         tp_ok=ProfitAt(symbol,buy,lots,entry,tp,currency,tp_pl);
         if(tp_ok) tp_total+=tp_pl; else tp_failed++;
      }
      if(has_sl)
      {
         sl_count++;
         sl_ok=ProfitAt(symbol,buy,lots,entry,sl,currency,sl_pl);
         if(sl_ok) sl_total+=sl_pl; else sl_failed++;
      }
      if(has_tp && has_sl)
      {
         paired++;
         if(tp_ok && sl_ok) { paired_tp+=tp_pl; paired_sl+=sl_pl; }
         else paired_failed++;
      }
   }

   string status="";
   if(tp_failed>0 || sl_failed>0) status="Unavailable calculation data";
   else if(!TerminalInfoInteger(TERMINAL_CONNECTED)) status="Offline | Last available FX quotes";
   g_panel_height=PANEL_HEIGHT+(status=="" ? 0 : 28);

   const string panel=g_prefix+"background";
   if(EnsureObject(panel,OBJ_RECTANGLE_LABEL))
   {
      StyleObject(panel);
      ObjectSetInteger(0,panel,OBJPROP_XDISTANCE,InpLeft);
      ObjectSetInteger(0,panel,OBJPROP_YDISTANCE,InpBottom+g_panel_height);
      ObjectSetInteger(0,panel,OBJPROP_XSIZE,PANEL_WIDTH);
      ObjectSetInteger(0,panel,OBJPROP_YSIZE,g_panel_height);
      ObjectSetInteger(0,panel,OBJPROP_BGCOLOR,InpBackground);
      ObjectSetInteger(0,panel,OBJPROP_COLOR,C'51,63,80');
      ObjectSetInteger(0,panel,OBJPROP_BORDER_TYPE,BORDER_FLAT);
   }
   const color muted=C'144,159,180';
   const color warning=C'255,199,103';
   Text("heading","POPIT",14,InpText,false,12);
   if(Text("currency",currency,16,muted,true))
      ObjectSetInteger(0,g_prefix+"currency",OBJPROP_XDISTANCE,InpLeft+PANEL_WIDTH-54);
   string scope=(InpScope==POPIT_ACCOUNT ? "Account" : _Symbol);
   if(InpFilterMagic) scope+=" | Magic "+IntegerToString(InpMagicNumber);
   Text("scope",scope+" | "+IntegerToString(positions)+" open",44,muted);
   Row("tp","At TP",
       tp_failed>0 ? "N/A - missing data" : (tp_count>0 ? Money(tp_total,currency) : "--"),76,
       tp_failed>0 ? warning : (tp_total>=0.0 ? InpPositive : InpNegative));
   Row("sl","At SL",
       sl_failed>0 ? "N/A - missing data" : (sl_count>0 ? Money(sl_total,currency) : "--"),104,
       sl_failed>0 ? warning : (sl_total>0.0 ? InpPositive : InpNegative));
   Row("reward","Reward / balance",tp_count>0 && tp_failed==0 ? Percent(tp_total,balance) : "N/A",136,InpPositive);
   Row("risk","Risk / balance",sl_count>0 && sl_failed==0 ? Percent(-sl_total,balance) : "N/A",160,InpNegative);
   double ratio=0.0;
   const bool ratio_ok=PopitRatio(paired,paired_failed,paired_tp,paired_sl,ratio);
   Row("ratio","Risk : reward",ratio_ok ? "1 : "+DoubleToString(ratio,2) : "N/A",188,InpText);
   if(status!="") Text("status",status,220,warning,false,9);
   else DeleteOwnedObject(g_prefix+"status");
   DrawToggle();
   ChartRedraw(0);
}

int OnInit()
{
   if(InpLeft<0 || InpBottom<0 || InpRefreshSeconds<1 || InpRefreshSeconds>60)
      return INIT_PARAMETERS_INCORRECT;
   g_collapsed=false;
   if(!RestorePanelState() || !ValidPanelPrefix())
   {
      Print("Popit: initialization refused because the instance prefix is invalid.");
      return INIT_FAILED;
   }
   const long instance=StringToInteger(StringSubstr(g_prefix,6,StringLen(g_prefix)-7))+1;
   IndicatorSetString(INDICATOR_SHORTNAME,"POPIT #"+IntegerToString(instance));
   DiscoverFx();
   if(!EventSetTimer(InpRefreshSeconds)) return INIT_FAILED;
   if(g_collapsed) HidePanel();
   else RefreshPanel();
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   EventKillTimer();
   if(ValidPanelPrefix())
   {
      const string state=StateObjectName();
      if(reason==REASON_CHARTCHANGE)
      {
         ObjectSetString(0,state,OBJPROP_TEXT,g_collapsed ? "1" : "0");
         ObjectSetString(0,state,OBJPROP_TOOLTIP,"restore:"+PanelSettings());
      }
      DeletePanelObjects();
      if(reason!=REASON_CHARTCHANGE) DeleteOwnedObject(state);
   }
   ArrayResize(g_owned_objects,0);
   g_prefix="";
   ChartRedraw(0);
}

void OnTimer() { RefreshPanel(); }

void OnChartEvent(const int id,const long &lparam,const double &dparam,const string &sparam)
{
   if(!ValidPanelPrefix() || id!=CHARTEVENT_OBJECT_CLICK || sparam!=g_prefix+"toggle") return;
   // Recreate the control when switching between the wide POPIT button and
   // the compact hide button. Resizing a live OBJ_BUTTON can leave its text
   // clipped/cached in MT5 even though its click target still works.
   DeleteOwnedObject(g_prefix+"toggle");
   g_collapsed=!g_collapsed;
   if(g_collapsed) HidePanel();
   else RefreshPanel();
}

int OnCalculate(const int rates_total,const int prev_calculated,const int begin,const double &price[])
{
   // Account state is polled on a timer, including while the chart receives no ticks.
   return rates_total;
}
