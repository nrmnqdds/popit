#ifndef POPIT_CORE_MQH
#define POPIT_CORE_MQH

// Pure price P/L in the instrument's profit currency. No account or chart access.
bool PopitRawProfit(const ENUM_SYMBOL_CALC_MODE mode,const bool buy,
                    const double lots,const double entry,const double exit_price,
                    const double contract,const double tick_size,const double tick_price,
                    double &result)
{
   result=0.0;
   if(lots<=0.0 || !MathIsValidNumber(entry) || !MathIsValidNumber(exit_price))
      return false;
   const double change=(exit_price-entry)*(buy ? 1.0 : -1.0);
   switch(mode)
   {
      case SYMBOL_CALC_MODE_FOREX:
      case SYMBOL_CALC_MODE_FOREX_NO_LEVERAGE:
      case SYMBOL_CALC_MODE_CFD:
      case SYMBOL_CALC_MODE_CFDINDEX:
      case SYMBOL_CALC_MODE_CFDLEVERAGE:
      case SYMBOL_CALC_MODE_EXCH_STOCKS:
      case SYMBOL_CALC_MODE_EXCH_STOCKS_MOEX:
         if(contract<=0.0 || !MathIsValidNumber(contract)) return false;
         result=change*contract*lots;
         break;
      case SYMBOL_CALC_MODE_FUTURES:
      case SYMBOL_CALC_MODE_EXCH_FUTURES:
      case SYMBOL_CALC_MODE_EXCH_FUTURES_FORTS:
         if(tick_size<=0.0 || tick_price<=0.0 ||
            !MathIsValidNumber(tick_size) || !MathIsValidNumber(tick_price)) return false;
         result=change/tick_size*tick_price*lots;
         break;
      default:
         // Bonds/collateral and unknown modes must never silently use a Forex formula.
         return false;
   }
   return MathIsValidNumber(result);
}

// Currency conversion uses bid for receiving a currency, ask for owing it.
double PopitConvertLeg(const double amount,const bool direct,const double bid,const double ask)
{
   if(direct) return amount*(amount>=0.0 ? bid : ask);
   return amount/(amount>=0.0 ? ask : bid);
}

bool PopitRatio(const int paired,const int failed,const double tp,const double sl,double &ratio)
{
   ratio=0.0;
   if(paired==0 || failed>0 || tp<=0.0 || sl>=0.0) return false;
   ratio=tp/(-sl);
   return MathIsValidNumber(ratio);
}
#endif
