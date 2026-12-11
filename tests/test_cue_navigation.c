#include "../CSCueNavigation.h"
#include <assert.h>
#include <stdio.h>
int main(void){
 assert(!CSNavChange(true,true,false,false));assert(!CSNavChange(false,false,false,false));
 assert(CSNavChange(true,false,false,false));assert(CSNavChange(false,false,true,false));assert(!CSNavChange(true,true,true,true));
 assert(CSNavRoleChange(true,true,false,false));assert(!CSNavRoleChange(true,false,true,true));assert(CSNavRoleChange(false,false,false,true));assert(!CSNavRoleChange(false,false,false,false));int role[]={4,7,12};assert(CSNavAtOrAfter(role,3,0)==4);assert(CSNavAtOrAfter(role,3,5)==7);assert(CSNavAtOrAfter(role,3,12)==12);
 assert(CSNavKeepCue(0,false));assert(!CSNavKeepCue(1,false));
 // Cue 0, other-only 1, unchanged 2, own change 3, act break after raw 4, next act own change 6, show end 8.
 int own[]={0,6,9,12,16},all[]={0,2,6,9,10,12,16};
 assert(CSNavNext(own,5,0)==6);assert(CSNavNext(all,7,0)==2);
 assert(CSNavNext(own,5,6)==9);assert(CSNavIsBreak(9)&&CSNavIndex(9)==4);
 assert(CSNavNext(own,5,9)==12);assert(CSNavPrevious(own,5,12)==9);
 assert(CSNavPrevious(own,5,9)==6);assert(CSNavPrevious(own,5,2)==0);
 assert(CSNavNext(own,5,12)==16);assert(CSNavNext(own,5,16)==16);
 // An act with no visible changes still gets an end-of-act event.
 int breaks[]={0,5,11,16};assert(CSNavNext(breaks,4,5)==11);assert(CSNavPrevious(breaks,4,11)==5);
 puts("Cue navigation tests passed");return 0;
}
