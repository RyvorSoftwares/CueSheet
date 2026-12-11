#ifndef CS_CUE_NAVIGATION_H
#define CS_CUE_NAVIGATION_H
#include <stdbool.h>
#include <stddef.h>
static inline bool CSNavChange(bool actionPresent,bool actionSame,bool notePresent,bool noteSame){return (actionPresent&&!actionSame)||(notePresent&&!noteSame);}
static inline bool CSNavRoleChange(bool explicitAssignment,bool assigned,bool changed,bool hasVariables){return explicitAssignment?assigned:(changed||hasVariables);}
static inline int CSNavAtOrAfter(const int *events,size_t n,int current){for(size_t i=0;i<n;i++)if(events[i]>=current)return events[i];return current;}
static inline bool CSNavKeepCue(int index,bool changed){return index==0||changed;}
static inline int CSNavEvent(int index,bool actBreak){return index*2+(actBreak?1:0);}
static inline int CSNavIndex(int event){return event/2;}
static inline bool CSNavIsBreak(int event){return (event&1)!=0;}
static inline int CSNavNext(const int *events,size_t n,int current){for(size_t i=0;i<n;i++)if(events[i]>current)return events[i];return current;}
static inline int CSNavPrevious(const int *events,size_t n,int current){for(size_t i=n;i>0;i--)if(events[i-1]<current)return events[i-1];return current;}
#endif
