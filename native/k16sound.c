// The echo of a place for the mixer of Godot, which has no convolution: two audio effects for game/audio/godot_sound.gd.
//
//   K16Send  on the bus of one sound: lets the sound through and adds a part of it (one side) to the input of the echo.
//   K16Echo  on the bus of the hearing: adds the echo of that input, convolved with the impulse responses of the places.
//
// The responses are those of `impulse()` in web/src/audio.js: the same seed, the same numbers, so the app has the echo of the page.
// The mixer processes the buses from the last one to the first one, so each K16Send must be on a bus after that of K16Echo. The
// mixer leaves out a bus without sound: K16Echo asks for its turn all the same, but what it gives then goes nowhere.
// One step of the mixer has 512 frames: a block of the convolution is as long, so the echo is not late. With another length it is
// one block late.
//
// tools/sound_lib.sh builds it; `godot --dump-gdextension-interface` writes the header.
#include "gdextension_interface.h"
#include <math.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#define BLOCK 512
#define SIZE (2 * BLOCK)
#define BINS (BLOCK + 1)
#define PLACES 2
#define EARLY 16
#define STEP 4096      // frames: the longest step of the mixer that the input of the echo holds
#define PI 3.14159265358979323846

typedef struct { void *text; } Name;      // a StringName of the engine

// ---------------------------------------------------------------- the engine

static GDExtensionClassLibraryPtr library;
static GDExtensionInterfaceClassdbRegisterExtensionClass5 register_class;
static GDExtensionInterfaceClassdbRegisterExtensionClassMethod register_method;
static GDExtensionInterfaceClassdbUnregisterExtensionClass unregister_class;
static GDExtensionInterfaceClassdbConstructObject2 construct;
static GDExtensionInterfaceObjectSetInstance set_instance;
static GDExtensionInterfaceStringNameNewWithLatin1Chars name_of;
static GDExtensionInterfaceRefSetObject ref_set;
static GDExtensionTypeFromVariantConstructorFunc to_float;

static Name n_send, n_send_instance, n_echo, n_echo_instance, n_effect, n_effect_instance, n_instantiate, n_process, n_process_silence, n_value;

// ---------------------------------------------------------------- the transform

static float cos_of[SIZE / 2], sin_of[SIZE / 2];
static uint16_t turned[SIZE];

static void transform_setup(void) {
	for (int i = 0; i < SIZE / 2; i++) {
		cos_of[i] = (float)cos(-2.0 * PI * i / SIZE);
		sin_of[i] = (float)sin(-2.0 * PI * i / SIZE);
	}
	for (int i = 0, j = 0; i < SIZE; i++) {
		turned[i] = (uint16_t)j;
		int bit = SIZE >> 1;
		for (; j & bit; bit >>= 1) j ^= bit;
		j ^= bit;
	}
}

// The spectrum of SIZE samples in place. `back` = from the spectrum to the samples, without the division by SIZE.
static void transform(float *re, float *im, int back) {
	for (int i = 0; i < SIZE; i++) {
		int j = turned[i];
		if (j > i) {
			float t = re[i]; re[i] = re[j]; re[j] = t;
			t = im[i]; im[i] = im[j]; im[j] = t;
		}
	}
	for (int size = 2; size <= SIZE; size *= 2) {
		int half = size / 2, step = SIZE / size;
		for (int a = 0; a < SIZE; a += size) {
			for (int k = 0; k < half; k++) {
				float c = cos_of[k * step], s = back ? -sin_of[k * step] : sin_of[k * step];
				int p = a + k, q = p + half;
				float tr = re[q] * c - im[q] * s, ti = re[q] * s + im[q] * c;
				re[q] = re[p] - tr; im[q] = im[p] - ti;
				re[p] += tr; im[p] += ti;
			}
		}
	}
}

// ---------------------------------------------------------------- the response of a place

typedef struct {
	int parts;                 // blocks of the response
	float *re[2], *im[2];      // of each side: parts x BINS
} Response;

typedef struct {
	double seconds, rt60, tail, damp, early[EARLY][2];
	int reflections;
	_Atomic(Response *) response;
	_Atomic float feed, glide;      // the part of the input that goes into this place, and the seconds of its change
} Place;

// The impulse response of web/src/audio.js: reflections, then a diffuse tail that falls 60 dB in `rt60` s and loses its high tones.
static void impulse(const Place *p, double rate, float *side[2], int n) {
	uint32_t seed = 0x2545f491u;
#define RANDOM() (seed ^= seed << 13, seed ^= seed >> 17, seed ^= seed << 5, (double)seed / 4294967296.0 * 2.0 - 1.0)
	for (int ch = 0; ch < 2; ch++) {
		float *data = side[ch];
		double lp = 0.0, energy = 0.0;
		for (int i = 0; i < n; i++) {
			double t = i / rate, a = exp(-2.0 * PI * (9000.0 * exp(-t * p->damp) + 300.0) / rate);
			double r = RANDOM();
			lp = lp * a + r * (1.0 - a);
			data[i] = (float)(lp * p->tail * pow(10.0, -3.0 * t / p->rt60) * fmin(1.0, t / 0.008));
		}
		for (int e = 0; e < p->reflections; e++) {
			double r = RANDOM();
			int from = (int)floor((p->early[e][0] + ch * 0.0007 * (1.0 + r)) * rate);      // the two ears hear a wall a little apart
			for (int k = 0; k < 96 && from + k < n; k++) {
				r = RANDOM();
				data[from + k] = (float)(data[from + k] + p->early[e][1] * r * exp(-k / 18.0));
			}
		}
		for (int i = 0; i < n; i++) energy += (double)data[i] * data[i];
		double s = 1.0 / sqrt(energy);
		for (int i = 0; i < n; i++) data[i] = (float)(data[i] * s);
	}
#undef RANDOM
}

static Response *response_of(const Place *p, double rate) {
	int n = (int)ceil(p->seconds * rate), parts = (n + BLOCK - 1) / BLOCK;
	float *side[2] = { calloc((size_t)parts * BLOCK, sizeof(float)), calloc((size_t)parts * BLOCK, sizeof(float)) };
	Response *r = calloc(1, sizeof(Response));
	float re[SIZE], im[SIZE];
	impulse(p, rate, side, n);
	r->parts = parts;
	for (int ch = 0; ch < 2; ch++) {
		r->re[ch] = malloc(sizeof(float) * parts * BINS);
		r->im[ch] = malloc(sizeof(float) * parts * BINS);
		for (int j = 0; j < parts; j++) {
			memcpy(re, side[ch] + (size_t)j * BLOCK, sizeof(float) * BLOCK);
			memset(re + BLOCK, 0, sizeof(float) * BLOCK);
			memset(im, 0, sizeof(im));
			transform(re, im, 0);
			memcpy(r->re[ch] + (size_t)j * BINS, re, sizeof(float) * BINS);
			memcpy(r->im[ch] + (size_t)j * BINS, im, sizeof(float) * BINS);
		}
		free(side[ch]);
	}
	return r;
}

// ---------------------------------------------------------------- the effects

typedef struct {
	atomic_int holders;
	int echo;
	_Atomic float send;        // K16Send: the part that goes to the echo
	atomic_int starts;         // K16Send: a new sound began, its part is there at once
	_Atomic float rate;        // K16Echo: frames in a second
	Place place[PLACES];
} Effect;

typedef struct {
	Response *response;        // the one that the history is for
	float *re, *im;            // the spectra of the last `parts` blocks of the input: parts x BINS
	float last[BLOCK];         // the block before
	float feed;
	int at, silent;            // the place of the newest block; blocks without input
} Run;

typedef struct {
	Effect *effect;            // NULL: made without its effect, it lets the sound through
	float send;                // K16Send: as it is now
	int starts;
	Run run[PLACES];
	float in[BLOCK], out[2][2 * BLOCK];      // K16Echo with a step that is not a block
	int held, ready, late;
} Instance;

static float wet[STEP];        // the input of the echo of this step of the mixer

static void drop(Effect *e) {
	// the responses stay: the thread of the mixer can still read them, and there are only as many as places
	if (atomic_fetch_sub(&e->holders, 1) == 1) free(e);
}

// One block of the echo of all places: `in` -> `left`, `right`.
static void echo_block(Instance *s, const float *in, float *left, float *right) {
	float re[SIZE], im[SIZE], yr[BINS], yi[BINS];
	float seconds = BLOCK / fmaxf(8000.f, atomic_load(&s->effect->rate));
	memset(left, 0, sizeof(float) * BLOCK);
	memset(right, 0, sizeof(float) * BLOCK);
	for (int p = 0; p < PLACES; p++) {
		Place *place = &s->effect->place[p];
		Run *run = &s->run[p];
		Response *r = atomic_load(&place->response);
		if (!r) continue;
		if (r != run->response) {
			free(run->re);
			free(run->im);
			run->re = calloc((size_t)r->parts * BINS, sizeof(float));
			run->im = calloc((size_t)r->parts * BINS, sizeof(float));
			run->response = r;
			run->at = 0;
			run->silent = r->parts;
		}
		float goal = atomic_load(&place->feed), glide = atomic_load(&place->glide);
		float to = glide > 0.f ? run->feed + (goal - run->feed) * (1.f - expf(-seconds / glide)) : goal;
		if (fabsf(to - goal) < 1e-5f) to = goal;
		float from = glide > 0.f ? run->feed : to;
		run->feed = to;
		int sounds = 0;
		for (int i = 0; i < BLOCK; i++) {
			re[BLOCK + i] = in[i] * (from + (to - from) * (float)(i + 1) / BLOCK);
			sounds |= re[BLOCK + i] != 0.f;
		}
		if (run->silent >= r->parts) {
			if (!sounds) continue;      // nothing of an older sound is left in the response
			memset(run->re, 0, sizeof(float) * (size_t)r->parts * BINS);
			memset(run->im, 0, sizeof(float) * (size_t)r->parts * BINS);
			memset(run->last, 0, sizeof(run->last));
		}
		run->silent = sounds ? 0 : run->silent + 1;
		memcpy(re, run->last, sizeof(run->last));
		memcpy(run->last, re + BLOCK, sizeof(run->last));
		memset(im, 0, sizeof(im));
		transform(re, im, 0);
		run->at = (run->at + 1) % r->parts;
		memcpy(run->re + (size_t)run->at * BINS, re, sizeof(float) * BINS);
		memcpy(run->im + (size_t)run->at * BINS, im, sizeof(float) * BINS);
		for (int ch = 0; ch < 2; ch++) {
			memset(yr, 0, sizeof(yr));
			memset(yi, 0, sizeof(yi));
			for (int j = 0; j < r->parts; j++) {
				size_t x = (size_t)((run->at - j + r->parts) % r->parts) * BINS, h = (size_t)j * BINS;
				const float *restrict xr = run->re + x, *restrict xi = run->im + x, *restrict hr = r->re[ch] + h, *restrict hi = r->im[ch] + h;
				for (int k = 0; k < BINS; k++) {
					yr[k] += xr[k] * hr[k] - xi[k] * hi[k];
					yi[k] += xr[k] * hi[k] + xi[k] * hr[k];
				}
			}
			memcpy(re, yr, sizeof(yr));
			memcpy(im, yi, sizeof(yi));
			for (int k = 1; k < BLOCK; k++) {
				re[SIZE - k] = yr[k];
				im[SIZE - k] = -yi[k];
			}
			transform(re, im, 1);
			float *out = ch ? right : left;
			for (int i = 0; i < BLOCK; i++) out[i] += re[BLOCK + i] * (1.f / SIZE);      // the second half: the first one has the end of the block before
		}
	}
}

// `_process(src, dst, frames)` of an instance.
static void process(GDExtensionClassInstancePtr self, const GDExtensionConstTypePtr *args, GDExtensionTypePtr ret) {
	(void)ret;
	Instance *s = self;
	const float *src = *(const float *const *)args[0];      // frames: left, right
	float *dst = *(float *const *)args[1];
	int n = (int)*(const int64_t *)args[2];
	memcpy(dst, src, sizeof(float) * 2 * (size_t)n);
	if (!s->effect || n > STEP) return;
	if (!s->effect->echo) {
		float from = s->send, to = atomic_load(&s->effect->send);
		int starts = atomic_load(&s->effect->starts);
		if (starts != s->starts) from = to;
		s->starts = starts;
		s->send = to;
		if (from == 0.f && to == 0.f) return;
		for (int i = 0; i < n; i++) wet[i] += 0.5f * (src[2 * i] + src[2 * i + 1]) * (from + (to - from) * (float)(i + 1) / (float)n);
		return;
	}
	if (n == BLOCK && !s->late) {
		float left[BLOCK], right[BLOCK];
		echo_block(s, wet, left, right);
		for (int i = 0; i < BLOCK; i++) {
			dst[2 * i] += left[i];
			dst[2 * i + 1] += right[i];
		}
	} else {
		if (!s->late) {      // one block of silence first, so that an output is always there
			s->late = 1;
			s->ready = BLOCK;
		}
		int taken = 0;
		for (int i = 0; i < n; i++) {
			s->in[s->held++] = wet[i];
			if (s->held == BLOCK) {
				s->ready -= taken;
				memmove(s->out[0], s->out[0] + taken, sizeof(float) * (size_t)s->ready);
				memmove(s->out[1], s->out[1] + taken, sizeof(float) * (size_t)s->ready);
				taken = 0;
				echo_block(s, s->in, s->out[0] + s->ready, s->out[1] + s->ready);
				s->ready += BLOCK;
				s->held = 0;
			}
			dst[2 * i] += s->out[0][taken];
			dst[2 * i + 1] += s->out[1][taken];
			taken++;
		}
		s->ready -= taken;
		memmove(s->out[0], s->out[0] + taken, sizeof(float) * (size_t)s->ready);
		memmove(s->out[1], s->out[1] + taken, sizeof(float) * (size_t)s->ready);
	}
	memset(wet, 0, sizeof(float) * (size_t)n);
}

static GDExtensionObjectPtr instance_of(Effect *e, int echo) {
	GDExtensionObjectPtr object = construct(&n_effect_instance);
	Instance *s = calloc(1, sizeof(Instance));
	if (e) {
		atomic_fetch_add(&e->holders, 1);
		s->effect = e;
	}
	set_instance(object, echo ? &n_echo_instance : &n_send_instance, s);
	return object;
}

static GDExtensionObjectPtr instance_new(void *echo, GDExtensionBool notify) {
	(void)notify;
	return instance_of(NULL, echo != NULL);
}

static void instance_free(void *echo, GDExtensionClassInstancePtr self) {
	(void)echo;
	Instance *s = self;
	if (s->effect) drop(s->effect);
	for (int p = 0; p < PLACES; p++) {
		free(s->run[p].re);
		free(s->run[p].im);
	}
	free(s);
}

static GDExtensionObjectPtr effect_new(void *echo, GDExtensionBool notify) {
	(void)notify;
	GDExtensionObjectPtr object = construct(&n_effect);
	Effect *e = calloc(1, sizeof(Effect));
	atomic_init(&e->holders, 1);
	e->echo = echo != NULL;
	set_instance(object, echo ? &n_echo : &n_send, e);
	return object;
}

static void effect_free(void *echo, GDExtensionClassInstancePtr self) {
	(void)echo;
	drop(self);
}

// `_instantiate()` of an effect: a bus asks for it.
static void instantiate(GDExtensionClassInstancePtr self, const GDExtensionConstTypePtr *args, GDExtensionTypePtr ret) {
	(void)args;
	Effect *e = self;
	ref_set(ret, instance_of(e, e->echo));
}

static GDExtensionClassCallVirtual effect_virtual(void *echo, GDExtensionConstStringNamePtr name, uint32_t hash) {
	(void)echo; (void)hash;
	return ((const Name *)name)->text == n_instantiate.text ? instantiate : NULL;
}

// `_process_silence()` of the instance of K16Echo: it works also when no sound comes into its bus, so that the parts of the places
// change in time.
static void always(GDExtensionClassInstancePtr self, const GDExtensionConstTypePtr *args, GDExtensionTypePtr ret) {
	(void)self; (void)args;
	*(uint8_t *)ret = 1;
}

static GDExtensionClassCallVirtual instance_virtual(void *echo, GDExtensionConstStringNamePtr name, uint32_t hash) {
	(void)hash;
	const void *text = ((const Name *)name)->text;
	return text == n_process.text ? process : echo && text == n_process_silence.text ? always : NULL;
}

// ---------------------------------------------------------------- the functions for the game: all arguments are numbers

typedef void (*Method)(Effect *e, const double *a);
typedef struct { Method run; int count; } Bound;

// K16Send.send(part, start): the part of the sound that goes to the echo. start 0: reached in one step of the mixer; else at once:
// a new sound begins on the bus.
static void send_set(Effect *e, const double *a) {
	atomic_store(&e->send, (float)a[0]);
	if (a[1] != 0.0) atomic_fetch_add(&e->starts, 1);
}

static Place *place_of(Effect *e, double i) { return i >= 0.0 && i < PLACES ? &e->place[(int)i] : NULL; }

// K16Echo.place(place, seconds, seconds for 60 dB, tail, loss of high tones per second): a new response, without reflections.
static void echo_place(Effect *e, const double *a) {
	Place *p = place_of(e, a[0]);
	if (!p) return;
	p->seconds = a[1]; p->rt60 = a[2]; p->tail = a[3]; p->damp = a[4];
	p->reflections = 0;
}

// K16Echo.reflection(place, seconds, gain).
static void echo_reflection(Effect *e, const double *a) {
	Place *p = place_of(e, a[0]);
	if (!p || p->reflections == EARLY) return;
	p->early[p->reflections][0] = a[1];
	p->early[p->reflections][1] = a[2];
	p->reflections++;
}

// K16Echo.build(place, frames in a second): computes the response. Not on the thread of the game: it needs some 10 ms.
static void echo_build(Effect *e, const double *a) {
	Place *p = place_of(e, a[0]);
	if (!p || a[1] < 8000.0 || p->seconds <= 0.0) return;
	atomic_store(&e->rate, (float)a[1]);
	atomic_store(&p->response, response_of(p, a[1]));
}

// K16Echo.feed(place, part of the input, seconds): the part of the input that goes into this place, reached in about so many seconds.
static void echo_feed(Effect *e, const double *a) {
	Place *p = place_of(e, a[0]);
	if (!p) return;
	atomic_store(&p->glide, (float)a[2]);
	atomic_store(&p->feed, (float)a[1]);
}

static void call(void *bound, GDExtensionClassInstancePtr self, const GDExtensionConstVariantPtr *args, GDExtensionInt count, GDExtensionVariantPtr ret, GDExtensionCallError *error) {
	(void)ret;
	const Bound *b = bound;
	double a[5];
	if (count != b->count) {
		error->error = count < b->count ? GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS : GDEXTENSION_CALL_ERROR_TOO_MANY_ARGUMENTS;
		error->expected = b->count;
		return;
	}
	for (int i = 0; i < b->count; i++) to_float(&a[i], (GDExtensionVariantPtr)args[i]);
	b->run(self, a);
}

static void call_typed(void *bound, GDExtensionClassInstancePtr self, const GDExtensionConstTypePtr *args, GDExtensionTypePtr ret) {
	(void)ret;
	const Bound *b = bound;
	double a[5];
	for (int i = 0; i < b->count; i++) a[i] = *(const double *)args[i];
	b->run(self, a);
}

static void bind(Name *owner, const char *title, Method run, int count) {
	static Bound all[8];
	static int used;
	static Name none;
	static void *no_text;      // an empty String
	Name name;
	GDExtensionPropertyInfo args[5];
	GDExtensionClassMethodArgumentMetadata kinds[5];
	Bound *b = &all[used++];
	b->run = run;
	b->count = count;
	name_of(&name, title, 1);
	for (int i = 0; i < count; i++) {
		args[i] = (GDExtensionPropertyInfo){ GDEXTENSION_VARIANT_TYPE_FLOAT, &n_value, &none, 0, &no_text, 6 };
		kinds[i] = GDEXTENSION_METHOD_ARGUMENT_METADATA_REAL_IS_DOUBLE;
	}
	GDExtensionClassMethodInfo info = { &name, b, call, call_typed, GDEXTENSION_METHOD_FLAGS_DEFAULT, 0, NULL, GDEXTENSION_METHOD_ARGUMENT_METADATA_NONE, (uint32_t)count, args, kinds, 0, NULL };
	register_method(library, owner, &info);
}

static void add_class(Name *name, Name *parent, void *echo, GDExtensionClassCreateInstance2 make, GDExtensionClassFreeInstance end, GDExtensionClassGetVirtual2 virtuals) {
	GDExtensionClassCreationInfo4 info;
	memset(&info, 0, sizeof(info));
	info.is_exposed = 1;
	info.create_instance_func = make;
	info.free_instance_func = end;
	info.get_virtual_func = virtuals;
	info.class_userdata = echo;
	register_class(library, name, parent, &info);
}

static void start(void *data, GDExtensionInitializationLevel level) {
	(void)data;
	static int echo;      // its address says "K16Echo" to the functions of a class
	if (level != GDEXTENSION_INITIALIZATION_SCENE) return;
	transform_setup();
	name_of(&n_send, "K16Send", 1);
	name_of(&n_send_instance, "K16SendInstance", 1);
	name_of(&n_echo, "K16Echo", 1);
	name_of(&n_echo_instance, "K16EchoInstance", 1);
	name_of(&n_effect, "AudioEffect", 1);
	name_of(&n_effect_instance, "AudioEffectInstance", 1);
	name_of(&n_instantiate, "_instantiate", 1);
	name_of(&n_process, "_process", 1);
	name_of(&n_process_silence, "_process_silence", 1);
	name_of(&n_value, "value", 1);
	add_class(&n_send_instance, &n_effect_instance, NULL, instance_new, instance_free, instance_virtual);
	add_class(&n_echo_instance, &n_effect_instance, &echo, instance_new, instance_free, instance_virtual);
	add_class(&n_send, &n_effect, NULL, effect_new, effect_free, effect_virtual);
	add_class(&n_echo, &n_effect, &echo, effect_new, effect_free, effect_virtual);
	bind(&n_send, "send", send_set, 2);
	bind(&n_echo, "place", echo_place, 5);
	bind(&n_echo, "reflection", echo_reflection, 3);
	bind(&n_echo, "build", echo_build, 2);
	bind(&n_echo, "feed", echo_feed, 3);
}

static void end(void *data, GDExtensionInitializationLevel level) {
	(void)data;
	if (level != GDEXTENSION_INITIALIZATION_SCENE) return;
	unregister_class(library, &n_echo);
	unregister_class(library, &n_send);
	unregister_class(library, &n_echo_instance);
	unregister_class(library, &n_send_instance);
}

__attribute__((visibility("default"))) GDExtensionBool k16sound_init(GDExtensionInterfaceGetProcAddress get, GDExtensionClassLibraryPtr lib, GDExtensionInitialization *init) {
	library = lib;
	register_class = (GDExtensionInterfaceClassdbRegisterExtensionClass5)get("classdb_register_extension_class5");
	register_method = (GDExtensionInterfaceClassdbRegisterExtensionClassMethod)get("classdb_register_extension_class_method");
	unregister_class = (GDExtensionInterfaceClassdbUnregisterExtensionClass)get("classdb_unregister_extension_class");
	construct = (GDExtensionInterfaceClassdbConstructObject2)get("classdb_construct_object2");
	set_instance = (GDExtensionInterfaceObjectSetInstance)get("object_set_instance");
	name_of = (GDExtensionInterfaceStringNameNewWithLatin1Chars)get("string_name_new_with_latin1_chars");
	ref_set = (GDExtensionInterfaceRefSetObject)get("ref_set_object");
	GDExtensionInterfaceGetVariantToTypeConstructor to_type = (GDExtensionInterfaceGetVariantToTypeConstructor)get("get_variant_to_type_constructor");
	if (!register_class || !register_method || !unregister_class || !construct || !set_instance || !name_of || !ref_set || !to_type) return 0;
	to_float = to_type(GDEXTENSION_VARIANT_TYPE_FLOAT);
	init->minimum_initialization_level = GDEXTENSION_INITIALIZATION_SCENE;
	init->userdata = NULL;
	init->initialize = start;
	init->deinitialize = end;
	return 1;
}
