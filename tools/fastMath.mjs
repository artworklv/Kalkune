// For a program with isnan() or isinf() Chrome on a Mac turns off the fast mathematics of the whole program (5 ms of a frame for the last pass),
// but only when it does not come from the cache of an earlier page. floatBitsToUint(x) & 0x7F800000u finds such a number too.
/** A text of a shader calls one of the two. */
export const slowMath = (text) => /\bis(nan|inf)\s*\(/.test(text.replace(/\/\*[^]*?\*\/|\/\/.*/g, ''));
