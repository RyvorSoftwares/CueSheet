#ifndef CS_SWIPE_H
#define CS_SWIPE_H
#include <stdbool.h>
// Positive reveal is a leftward drag. Never reveal beyond the trailing action width.
static inline double CSSwipeOffset(double initial,double translation,double width){
    double x=initial-translation;return x<0?0:x>width?width:x;
}
static inline bool CSSwipeHorizontal(double vx,double vy,bool open){
    double x=vx<0?-vx:vx,y=vy<0?-vy:vy;
    return x>1.35*y&&x>0&&(open||vx<0);
}
static inline bool CSSwipeFinish(double reveal,double width,double velocity){
    if(width<=0)return false;
    if(velocity>350)return false;
    return reveal>=width*.5||(reveal>=18&&velocity<-350);
}
#endif
