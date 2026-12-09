#ifndef CS_SCENE_H
#define CS_SCENE_H
#include <stdbool.h>
#include <stddef.h>
static inline bool CSSceneDigit(char c){return c>='0'&&c<='9';}
static inline bool CSSceneValid(const char *s){if(!s||!*s)return false;size_t n=0;for(;*s;s++,n++)if(n>=16||(!CSSceneDigit(*s)&&!(*s>='A'&&*s<='Z')))return false;return true;}
static inline bool CSSceneNumeric(const char *s){if(!s||!*s)return false;for(;*s;s++)if(!CSSceneDigit(*s))return false;return true;}
static inline int CSSceneCompare(const char *a,const char *b){
    while(*a&&*b){
        if(CSSceneDigit(*a)&&CSSceneDigit(*b)){
            const char *ae=a,*be=b;while(CSSceneDigit(*ae))ae++;while(CSSceneDigit(*be))be++;
            const char *x=a,*y=b;while(x<ae&&*x=='0')x++;while(y<be&&*y=='0')y++;
            if(ae-x!=be-y)return ae-x<be-y?-1:1;
            while(x<ae){if(*x!=*y)return *x<*y?-1:1;x++;y++;}
            if(ae-a!=be-b)return ae-a<be-b?-1:1;
            a=ae;b=be;
        }else{if(*a!=*b)return *a<*b?-1:1;a++;b++;}
    }return *a?1:*b?-1:0;
}
#endif
