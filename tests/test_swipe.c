#include "../CSSwipe.h"
#include <assert.h>
#include <stdio.h>
int main(void){
 assert(CSSwipeHorizontal(-100,20,false));assert(!CSSwipeHorizontal(-10,100,false));
 assert(!CSSwipeHorizontal(100,0,false));assert(CSSwipeHorizontal(100,0,true));
 assert(CSSwipeOffset(0,-200,96)==96);assert(CSSwipeOffset(96,120,96)==0);
 assert(CSSwipeOffset(0,-35,96)==35);assert(!CSSwipeFinish(35,96,0));
 assert(CSSwipeFinish(60,96,0));assert(CSSwipeFinish(20,96,-500));
 assert(!CSSwipeFinish(5,96,-500));assert(!CSSwipeFinish(80,96,500));
 puts("Swipe reveal tests passed");return 0;
}
