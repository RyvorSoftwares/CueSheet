#include "../CSLayout.h"
#include <assert.h>
#include <stdio.h>
int main(void){
    assert(CSColumn(736,2,12)==362);assert(CSColumn(736,3,12)*3+24==736);
    assert(CSFormContentWidth(768)==720);assert(CSFormContentWidth(320)==288);
    for(int h=600;h<=1024;h+=24){for(int p=0;p<=1;p++)for(int t=0;t<=1;t++)for(int k=0;k<=1;k++){
        CSShowMetrics m=CSShowLayout(h,p,t,k,0,90);
        double used=2*m.pad+m.header+m.control+m.nav+3*m.gap+(k?m.tools+m.gap:0)+(p?m.preview+24+m.gap:0)+(t?m.trigger+m.gap:0)+m.main;
        assert(used<=h+0.001&&used>=h-0.001);assert(m.main>0);assert(m.control>=44);if(k)assert(m.tools>=44);
    }}
    puts("Shared UI layout tests passed");return 0;
}
