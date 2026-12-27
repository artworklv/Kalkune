#ifndef DEPTH_INC
#define DEPTH_INC
// The page makes this true in the programs of the depth and the shadows (web/src/shaders.js): they need no light and no colour,
// and without them the driver is faster.
const bool ONLY_DEPTH = false;
#endif
