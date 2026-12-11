#include "../CSEntrance.h"
#include <assert.h>
#include <stdio.h>
int main(void){assert(CSEntranceIndex("")==0);assert(CSEntranceIndex("invalid")==-1);for(int i=1;i<7;i++){CSEntry e=CSEntries[i];assert(CSEntranceIndex(e.key)==i);assert(e.x2>.24&&e.x2<.76&&e.y2>.24&&e.y2<.70);}
assert(CSEntries[1].x1<CSEntries[1].x2&&CSEntries[2].x1>CSEntries[2].x2);
assert(CSEntries[5].x1>CSEntries[5].x2&&CSEntries[6].x1<CSEntries[6].x2);
assert(CSEntries[3].x1<CSEntries[4].x1);for(int i=3;i<=4;i++){assert(CSEntries[i].y1>.70&&CSEntries[i].y2<CSEntries[i].y1);}
assert(CSEntries[1].y1>CSEntries[6].y1);puts("Entrance directions passed");return 0;}
