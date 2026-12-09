#include "../CSActPlan.h"
#include <assert.h>
#include <stdio.h>
int main(void){assert(CSActCount(2,1)==2);assert(CSActCount(0,4)==4);assert(CSActCount(1,3)==3);assert(CSActCount(0,0)==1);assert(CSActCount(9999,1)==999);assert(CSActCountAllowed(3,1));assert(CSActCountAllowed(2,2));assert(!CSActCountAllowed(1,2));assert(!CSActCountAllowed(0,1));assert(!CSActCountAllowed(1000,1));puts("Act count migration and validation tests passed");return 0;}
