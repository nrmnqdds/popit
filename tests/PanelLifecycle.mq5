// Runs only in the disposable, credential-free terminal created by Test-Panel.ps1.
#define POPIT_PANEL_TEST
#define OnInit PanelInit
#define OnDeinit PanelDeinit
#define OnTimer PanelTimer
#define OnChartEvent PanelChartEvent
#define OnCalculate PanelCalculate
// Scripts cannot subscribe to timer events; the native indicator test below
// covers the real timer API. All object operations remain native in both tests.
#define EventSetTimer TestSetTimer
#include "../Popit.mq5"
#undef EventSetTimer
#undef OnInit
#undef OnDeinit
#undef OnTimer
#undef OnChartEvent
#undef OnCalculate

int report=INVALID_HANDLE;
int failures=0;
int checks=0;
string null_prefix; // Intentionally NULL: reproduce the original defect.
long drawings_chart=0;
string collision_name="Popit_0_heading";

bool TestSetTimer(const int seconds) { return seconds>0; }

void Check(const bool pass,const string label)
{
   checks++;
   if(!pass) failures++;
   FileWrite(report,(pass ? "PASS " : "FAIL ")+label);
   FileFlush(report);
}

void ResetInstance()
{
   g_prefix="";
   g_collapsed=false;
   g_panel_height=PANEL_HEIGHT;
   ArrayResize(g_owned_objects,0);
}

void Click(const string name)
{
   const long lparam=0;
   const double dparam=0;
   PanelChartEvent(CHARTEVENT_OBJECT_CLICK,lparam,dparam,name);
}

void CheckDrawings()
{
   Check(ObjectFind(drawings_chart,"User line")>=0 && ObjectGetDouble(drawings_chart,"User line",OBJPROP_PRICE)==1.2345,"unrelated horizontal line preserved");
   Check(ObjectFind(drawings_chart,"User rectangle")>=0 && ObjectGetDouble(drawings_chart,"User rectangle",OBJPROP_PRICE,1)==1.3,"unrelated rectangle preserved");
   Check(ObjectGetString(drawings_chart,"background",OBJPROP_TEXT)=="user label","unprefixed background label preserved");
   Check(ObjectGetString(drawings_chart,"toggle",OBJPROP_TEXT)=="user label","unprefixed toggle label preserved");
   Check(ObjectGetString(drawings_chart,"state",OBJPROP_TEXT)=="user label","unprefixed state label preserved");
   Check(ObjectGetString(drawings_chart,collision_name,OBJPROP_TEXT)=="user label","colliding Popit-like name preserved");
}

void SeedDrawings()
{
   ObjectCreate(drawings_chart,"User line",OBJ_HLINE,0,0,1.2345);
   ObjectCreate(drawings_chart,"User rectangle",OBJ_RECTANGLE,0,D'2023.01.01',1.2,D'2023.01.02',1.3);
   string sentinels[]={"background","toggle","state",collision_name};
   for(int i=0;i<ArraySize(sentinels);i++)
   {
      ObjectCreate(drawings_chart,sentinels[i],OBJ_LABEL,0,0,0);
      ObjectSetString(drawings_chart,sentinels[i],OBJPROP_TEXT,"user label");
   }
}

bool WaitObject(const string name,const bool exists,const int timeout=5000)
{
   const ulong start=GetTickCount64();
   do
   {
      if((ObjectFind(drawings_chart,name)>=0)==exists) return true;
      Sleep(25);
   } while(GetTickCount64()-start<(ulong)timeout);
   return false;
}

void OnStart()
{
   // Refuse to run against a user's terminal or chart.
   if(StringFind(TerminalInfoString(TERMINAL_DATA_PATH),"panel-runtime")<0 || AccountInfoInteger(ACCOUNT_LOGIN)!=0) return;
   report=FileOpen("panel-results.txt",FILE_WRITE|FILE_TXT|FILE_SHARE_READ);
   if(report==INVALID_HANDLE) return;
   Check(null_prefix==NULL && null_prefix!="" && StringLen(null_prefix)==0,"reproduce NULL-versus-empty allocation bug in native MQL5");
   SeedDrawings();

   g_prefix=NULL;
   HidePanel();
   PanelDeinit(REASON_REMOVE);
   CheckDrawings();
   g_prefix="";
   HidePanel();
   PanelDeinit(REASON_REMOVE);
   CheckDrawings();
   g_prefix="Popit_";
   HidePanel();
   PanelDeinit(REASON_REMOVE);
   CheckDrawings();

   ResetInstance();
   Check(PanelInit()==INIT_SUCCEEDED,"fresh initialization succeeds");
   Check(g_prefix=="Popit_1_","namespace allocation skips colliding user object");
   const string prefix=g_prefix;
   Check(ObjectFind(0,prefix+"background")>=0,"expanded panel drawn");
   ObjectCreate(0,prefix+"foreign",OBJ_LABEL,0,0,0);
   ObjectSetString(0,prefix+"foreign",OBJPROP_TEXT,"owned by user");
   Check(!EnsureObject(prefix+"foreign",OBJ_LABEL),"pre-existing unowned object cannot be adopted");
   DeleteOwnedObject(prefix+"foreign");
   Check(ObjectGetString(0,prefix+"foreign",OBJPROP_TEXT)=="owned by user","single-object deletion refuses unowned object inside namespace");
   Click(prefix+"toggle");
   Check(g_collapsed && ObjectFind(0,prefix+"background")<0,"hide removes the panel");
   Check(ObjectGetString(0,prefix+"toggle",OBJPROP_TEXT)=="POPIT","only reopen control displayed");
   PanelTimer();
   Check(ObjectFind(0,prefix+"background")<0,"timer cannot reopen collapsed panel");
   CheckDrawings();
   Check(ObjectGetString(0,prefix+"foreign",OBJPROP_TEXT)=="owned by user","collapse preserves unowned object inside namespace");
   PanelDeinit(REASON_CHARTCHANGE);
   ResetInstance();
   Check(PanelInit()==INIT_SUCCEEDED && g_collapsed,"collapsed state restored after unload/reload");
   Check(ObjectFind(0,prefix+"background")<0,"reload does not draw an expanded panel");
   Click(g_prefix+"toggle");
   Check(!g_collapsed && ObjectFind(0,g_prefix+"background")>=0,"reopen redraws panel");
   PanelDeinit(REASON_REMOVE);
   Check(ObjectFind(0,prefix+"toggle")<0 && ObjectFind(0,"PopitState_"+prefix)<0,"removal deletes panel and state marker");
   Check(ObjectGetString(0,prefix+"foreign",OBJPROP_TEXT)=="owned by user","removal preserves unowned object inside namespace");
   CheckDrawings();
   ResetInstance();
   Check(PanelInit()==INIT_SUCCEEDED && !g_collapsed,"reattach starts expanded");
   PanelDeinit(REASON_REMOVE);

   // Drive real indicator loading, queued chart events and real timeframe reloads.
   // Use another chart so timeframe changes do not terminate the controller script.
   drawings_chart=ChartOpen(_Symbol,PERIOD_M1);
   Check(drawings_chart>0 && drawings_chart!=ChartID(),"isolated integration chart opened");
   Check(ChartApplyTemplate(drawings_chart,"PanelLifecycle.tpl"),"native indicator template applied");
   const string runtime_prefix="Popit_0_";
   if(WaitObject(runtime_prefix+"background",true))
   {
      Check(true,"native indicator initialized with prefixed objects");
      collision_name="Popit_99_heading";
      SeedDrawings();
      EventChartCustom(drawings_chart,1,0,0,runtime_prefix+"toggle");
      Check(WaitObject(runtime_prefix+"background",false),"native click hides panel");
      ENUM_TIMEFRAMES periods[]={PERIOD_M5,PERIOD_H1,PERIOD_M1};
      for(int i=0;i<ArraySize(periods);i++)
      {
         Check(ChartSetSymbolPeriod(drawings_chart,_Symbol,periods[i]),"timeframe change queued");
         Sleep(1500);
         Check(ChartPeriod(drawings_chart)==periods[i],"target chart reached requested timeframe");
         Check(ObjectFind(drawings_chart,runtime_prefix+"background")<0 && ObjectGetString(drawings_chart,runtime_prefix+"toggle",OBJPROP_TEXT)=="POPIT","real timeframe change preserves collapsed state");
         CheckDrawings();
      }
      EventChartCustom(drawings_chart,1,0,0,runtime_prefix+"toggle");
      Check(WaitObject(runtime_prefix+"background",true),"native click reopens panel after timeframe changes");
      Check(ChartIndicatorDelete(drawings_chart,0,"POPIT #1"),"native indicator removed");
      Check(WaitObject(runtime_prefix+"toggle",false),"native removal cleans objects");
      Check(ObjectFind(drawings_chart,"PopitState_"+runtime_prefix)<0,"native removal cleans saved state");
      CheckDrawings();
   }
   else Check(false,"native indicator initialized with prefixed objects");
   ChartClose(drawings_chart);

   drawings_chart=ChartOpen(_Symbol,PERIOD_M1);
   Check(ChartApplyTemplate(drawings_chart,"PanelMultiple.tpl"),"two-instance template applied");
   Check(WaitObject("Popit_1_background",true),"both native instances initialized");
   const long first_left=ObjectGetInteger(drawings_chart,"Popit_0_background",OBJPROP_XDISTANCE);
   const long second_left=ObjectGetInteger(drawings_chart,"Popit_1_background",OBJPROP_XDISTANCE);
   Check((first_left==16 && second_left==400) || (first_left==400 && second_left==16),"two instances use distinct configured offsets");
   SeedDrawings();
   EventChartCustom(drawings_chart,1,0,0,"Popit_0_toggle");
   Check(WaitObject("Popit_0_background",false) && ObjectFind(drawings_chart,"Popit_1_background")>=0,"first instance collapses independently");
   const long separate_chart=ChartOpen(_Symbol,PERIOD_M1);
   Check(ChartApplyTemplate(separate_chart,"PanelLifecycle.tpl"),"separate chart indicator attached");
   Sleep(500);
   Check(ChartSetSymbolPeriod(drawings_chart,_Symbol,PERIOD_M15),"two-instance timeframe change queued");
   Sleep(1500);
   Check(ObjectGetString(drawings_chart,"Popit_0_toggle",OBJPROP_TEXT)=="POPIT" && ObjectFind(drawings_chart,"Popit_0_background")<0,"first instance stays collapsed after timeframe change");
   Check(ObjectFind(drawings_chart,"Popit_1_background")>=0 && ObjectGetInteger(drawings_chart,"Popit_1_background",OBJPROP_XDISTANCE)==second_left,"second instance stays expanded at its own offset");
   Check(ObjectFind(separate_chart,"Popit_0_background")>=0,"other chart remains expanded");
   CheckDrawings();
   EventChartCustom(drawings_chart,1,0,0,"Popit_0_toggle");
   Check(WaitObject("Popit_0_background",true),"first instance reopens independently");
   EventChartCustom(drawings_chart,1,0,0,"Popit_1_toggle");
   Check(WaitObject("Popit_1_background",false),"second instance collapses independently");
   Check(ChartIndicatorDelete(drawings_chart,0,"POPIT #1"),"first of two native indicators removed");
   Check(WaitObject("Popit_0_toggle",false) && ObjectFind(drawings_chart,"Popit_1_toggle")>=0,"removing first instance leaves second instance intact");
   Check(ChartIndicatorDelete(drawings_chart,0,"POPIT #2"),"remaining native indicator removed while collapsed");
   Check(WaitObject("Popit_1_toggle",false) && ObjectFind(drawings_chart,"Popit_0_toggle")<0,"two-instance removal cleans all controls");
   CheckDrawings();
   ChartClose(drawings_chart);
   ChartClose(separate_chart);
   FileWrite(report,StringFormat("RESULT %d checks, %d failures",checks,failures));
   FileClose(report);
}
