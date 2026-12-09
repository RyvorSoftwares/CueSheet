#include "../CSScene.h"
#include <assert.h>
#include <stdio.h>
int main(void){assert(CSSceneValid("7A"));assert(CSSceneValid("A7"));assert(!CSSceneValid("7 A"));assert(!CSSceneValid("7/a"));assert(!CSSceneValid(""));assert(!CSSceneValid("12345678901234567"));assert(CSSceneNumeric("7"));assert(!CSSceneNumeric("7A"));assert(CSSceneCompare("7","7A")<0);assert(CSSceneCompare("7A","7B")<0);assert(CSSceneCompare("7B","8")<0);assert(CSSceneCompare("9","10")<0);assert(CSSceneCompare("7A2","7A10")<0);assert(CSSceneCompare("7A","7A")==0);puts("Scene identifier tests passed");return 0;}
