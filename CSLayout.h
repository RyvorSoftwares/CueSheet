#ifndef CS_LAYOUT_H
#define CS_LAYOUT_H
// Shared logical-point metrics. Native controls remain at least 44pt on iPad.
enum { CSPad=16, CSGap=12, CSInset=16, CSRadius=8, CSLabelGap=4, CSFieldHeight=48, CSControlHeight=44, CSNavHeight=60, CSRowHeight=64, CSFormWidth=720 };
static inline double CSMax(double a,double b){return a>b?a:b;}
static inline double CSMin(double a,double b){return a<b?a:b;}
static inline double CSColumn(double width,int count,double gap){return count>0?CSMax(0,(width-(count-1)*gap)/count):0;}
static inline double CSFormContentWidth(double width){return CSMax(0,CSMin(CSFormWidth,width-2*CSPad));}
typedef struct {double pad,gap,header,control,nav,tools,preview,trigger,main;} CSShowMetrics;
static inline CSShowMetrics CSShowLayout(double height,int preview,int trigger,int tools,int stacked,double desiredTrigger){
    CSShowMetrics m={CSPad,CSGap,64,CSControlHeight,CSNavHeight,tools?CSControlHeight:0,0,0,0};
    if(height<520){m.pad=8;m.gap=8;m.header=52;m.nav=48;}
    double fixed=2*m.pad+m.header+m.control+m.nav+3*m.gap+(tools?m.tools+m.gap:0);
    double available=CSMax(0,height-fixed);
    if(preview){m.preview=CSMin(112,CSMax(0,available*.24));m.preview=CSMin(m.preview,CSMax(0,available-24-m.gap));available=CSMax(0,available-m.preview-24-m.gap);}
    if(trigger){m.trigger=CSMin(CSMax(64,desiredTrigger),available*.34);available=CSMax(0,available-m.trigger-m.gap);}
    m.main=available;
    (void)stacked;return m;
}
#endif
