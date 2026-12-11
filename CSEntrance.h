#ifndef CS_ENTRANCE_H
#define CS_ENTRANCE_H
#include <string.h>
// Viewed from the house: stage left is on the viewer's right.
// Stage bounds: x=.24-.76, y=.24-.70. House side entrances are downstage;
// stage wings are farther upstage. Auditorium entries come from below the front.
typedef struct {const char *key,*label;double x1,y1,x2,y2;} CSEntry;
static const CSEntry CSEntries[]={
 {"","Not specified",0,0,0,0},
 {"houseLeft","House left",.04,.59,.38,.59},
 {"houseRight","House right",.96,.59,.62,.59},
 {"auditoriumLeft","Auditorium left",.35,.91,.35,.52},
 {"auditoriumRight","Auditorium right",.65,.91,.65,.52},
 {"stageLeft","Stage left",.96,.35,.62,.35},
 {"stageRight","Stage right",.04,.35,.38,.35}
};
static inline int CSEntranceIndex(const char *key){if(!key)return 0;for(int i=0;i<7;i++)if(strcmp(key,CSEntries[i].key)==0)return i;return -1;}
#endif
