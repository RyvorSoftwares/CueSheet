#ifndef CS_INK_GESTURE_H
#define CS_INK_GESTURE_H
#include <stdbool.h>
// Coordinates are logical UIKit points. Crossing the radius is irreversible.
#define CS_INK_DRAG_RADIUS 22.0
#define CS_INK_TAP_SECONDS 0.55
typedef struct { double x,y,start; bool drawing; } CSInkGesture;
typedef enum { CSInkIgnore, CSInkTap, CSInkDraw } CSInkResult;
static inline CSInkGesture CSInkBegin(double x,double y,double time){return (CSInkGesture){x,y,time,false};}
static inline void CSInkMove(CSInkGesture *g,double x,double y){
    double dx=x-g->x,dy=y-g->y;
    if(dx*dx+dy*dy>=CS_INK_DRAG_RADIUS*CS_INK_DRAG_RADIUS)g->drawing=true;
}
static inline CSInkResult CSInkEnd(CSInkGesture g,double time){
    if(g.drawing)return CSInkDraw;
    return time>=g.start&&time-g.start<=CS_INK_TAP_SECONDS?CSInkTap:CSInkIgnore;
}
#endif
