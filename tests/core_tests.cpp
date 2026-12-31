// Compile the production MQL5 core as C++; only platform names are adapted.
// No C++ runtime dependency: this also runs on toolchains without Windows SDK headers.
extern "C" { int _fltused = 0; } // MSVC's floating-point-use marker.
enum ENUM_SYMBOL_CALC_MODE
{
    SYMBOL_CALC_MODE_FOREX, SYMBOL_CALC_MODE_FOREX_NO_LEVERAGE,
    SYMBOL_CALC_MODE_CFD, SYMBOL_CALC_MODE_CFDINDEX, SYMBOL_CALC_MODE_CFDLEVERAGE,
    SYMBOL_CALC_MODE_EXCH_STOCKS, SYMBOL_CALC_MODE_EXCH_STOCKS_MOEX,
    SYMBOL_CALC_MODE_FUTURES, SYMBOL_CALC_MODE_EXCH_FUTURES,
    SYMBOL_CALC_MODE_EXCH_FUTURES_FORTS, SYMBOL_CALC_MODE_EXCH_BONDS
};
bool MathIsValidNumber(double value) { return value - value == 0.0; }
#include "../PopitCore.mqh"
int failures = 0;
int checks = 0;
int first_failure = 0;
void Check(bool pass, const char*)
{
    ++checks;
    if (!pass) { ++failures; if (first_failure == 0) first_failure = checks; }
}
void Near(double actual, double expected, const char* name)
{
    const double difference = actual - expected;
    Check((difference < 0 ? -difference : difference) < 1e-7, name);
}
int main()
{
    double value = 0;
    Check(PopitRawProfit(SYMBOL_CALC_MODE_FOREX, true, 0.1, 1.10, 1.12, 100000, 0, 0, value), "Forex buy supported");
    Near(value, 200, "0.1 lot EURUSD buy TP = 200 USD");
    PopitRawProfit(SYMBOL_CALC_MODE_FOREX, true, 0.1, 1.10, 1.09, 100000, 0, 0, value);
    Near(value, -100, "Forex buy SL = -100 USD");
    PopitRawProfit(SYMBOL_CALC_MODE_FOREX, false, 0.1, 1.10, 1.08, 100000, 0, 0, value);
    Near(value, 200, "Forex sell TP");
    PopitRawProfit(SYMBOL_CALC_MODE_FOREX, false, 0.1, 1.10, 1.11, 100000, 0, 0, value);
    Near(value, -100, "Forex sell SL");
    PopitRawProfit(SYMBOL_CALC_MODE_FOREX, true, 0.1, 1.10, 1.105, 100000, 0, 0, value);
    Near(value, 50, "SL beyond entry preserves locked profit");
    PopitRawProfit(SYMBOL_CALC_MODE_FOREX, true, 0.1, 1.10, 1.10, 100000, 0, 0, value);
    Near(value, 0, "Break-even stop");
    PopitRawProfit(SYMBOL_CALC_MODE_CFD, true, 0.2, 2000, 2015, 100, 0, 0, value);
    Near(value, 300, "Gold CFD contract size");
    PopitRawProfit(SYMBOL_CALC_MODE_CFDINDEX, false, 2, 20000, 19990, 1, 0, 0, value);
    Near(value, 20, "Index CFD");
    PopitRawProfit(SYMBOL_CALC_MODE_EXCH_STOCKS, true, 3, 100, 110, 1, 0, 0, value);
    Near(value, 30, "Stock contract");
    PopitRawProfit(SYMBOL_CALC_MODE_FUTURES, true, 2, 5000, 5001, 0, 0.25, 12.5, value);
    Near(value, 100, "Futures tick size and price");
    PopitRawProfit(SYMBOL_CALC_MODE_EXCH_FUTURES_FORTS, false, 1, 100, 101, 0, 0.5, 5, value);
    Near(value, -10, "FORTS short loss");
    Check(!PopitRawProfit(SYMBOL_CALC_MODE_EXCH_BONDS, true, 1, 100, 101, 1, 1, 1, value), "Bonds rejected");
    Check(!PopitRawProfit(SYMBOL_CALC_MODE_FOREX, true, 0, 1, 2, 1, 0, 0, value), "Zero volume rejected");
    Check(!PopitRawProfit(SYMBOL_CALC_MODE_CFD, true, 1, 1, 2, 0, 0, 0, value), "Missing contract rejected");
    Check(!PopitRawProfit(SYMBOL_CALC_MODE_FUTURES, true, 1, 1, 2, 0, 0, 1, value), "Missing tick size rejected");
    Check(!PopitRawProfit(SYMBOL_CALC_MODE_FUTURES, true, 1, 1, 2, 0, 1, 0, value), "Missing tick price rejected");
    volatile double zero = 0.0;
    const double invalid = zero / zero;
    Check(!PopitRawProfit(SYMBOL_CALC_MODE_FOREX, true, 1, invalid, 2, 1, 0, 0, value), "Invalid entry rejected");
    Near(PopitConvertLeg(100, true, 4.4, 4.5), 440, "Direct gain uses bid");
    Near(PopitConvertLeg(-100, true, 4.4, 4.5), -450, "Direct loss uses ask");
    Near(PopitConvertLeg(450, false, 4.4, 4.5), 100, "Inverse gain uses ask");
    Near(PopitConvertLeg(-440, false, 4.4, 4.5), -100, "Inverse loss uses bid");
    Near(PopitConvertLeg(PopitConvertLeg(100, false, 0.8, 1.0), true, 4.4, 4.5), 440, "Two-leg conversion");
    Check(PopitRatio(2, 0, 600, -200, value), "Paired ratio supported");
    Near(value, 3, "Aggregate risk:reward = 1:3");
    Check(!PopitRatio(0, 0, 600, -200, value), "No paired positions means N/A");
    Check(!PopitRatio(2, 1, 600, -200, value), "Missing paired data means N/A");
    Check(!PopitRatio(1, 0, 200, 50, value), "Locked profit has no loss ratio");
    Check(!PopitRatio(1, 0, 200, 0, value), "Zero risk has no finite ratio");
    Check(!PopitRatio(1, 0, -20, -100, value), "Negative reward has no ratio");
    return failures == 0 ? 0 : first_failure;
}
