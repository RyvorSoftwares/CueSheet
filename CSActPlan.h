#ifndef CS_ACT_PLAN_H
#define CS_ACT_PLAN_H
#include <stdbool.h>
static inline int CSActCount(int configured,int required){if(required<1)required=1;if(required>999)required=999;if(configured<1)configured=1;if(configured>999)configured=999;return configured>required?configured:required;}
static inline bool CSActCountAllowed(int count,int required){return count>=1&&count<=999&&count>=required;}
#endif
