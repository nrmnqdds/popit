// Test-only adapter: send custom event 1 to exercise the real click handler.
#property indicator_chart_window
#property indicator_plots 0
#property indicator_buffers 0
#define OnChartEvent PopitChartEvent
#include "../Popit.mq5"
#undef OnChartEvent

void OnChartEvent(const int id,const long &lparam,const double &dparam,const string &sparam)
{
   if(id==CHARTEVENT_CUSTOM+1)
      PopitChartEvent(CHARTEVENT_OBJECT_CLICK,lparam,dparam,sparam);
   else PopitChartEvent(id,lparam,dparam,sparam);
}
