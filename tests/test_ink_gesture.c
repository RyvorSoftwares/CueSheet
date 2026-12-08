#include "../CSInkGesture.h"
#include <assert.h>
#include <stdio.h>
int main(void){
    CSInkGesture g=CSInkBegin(50,50,0);
    assert(CSInkEnd(g,.1)==CSInkTap);
    CSInkMove(&g,62,58);assert(CSInkEnd(g,.2)==CSInkTap);
    CSInkMove(&g,71,50);assert(CSInkEnd(g,.3)==CSInkTap);
    CSInkMove(&g,72,50);assert(CSInkEnd(g,.1)==CSInkDraw);
    CSInkMove(&g,50,50);assert(CSInkEnd(g,.2)==CSInkDraw);
    g=CSInkBegin(10,10,1);assert(CSInkEnd(g,1.8)==CSInkIgnore);
    CSInkMove(&g,26,26);assert(CSInkEnd(g,2.0)==CSInkDraw);
    g=CSInkBegin(100,100,3);CSInkMove(&g,110,110);CSInkMove(&g,90,90);assert(CSInkEnd(g,3.2)==CSInkTap);
    puts("Ink gesture tests passed");return 0;
}
