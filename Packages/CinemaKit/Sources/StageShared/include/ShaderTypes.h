// Memory layouts shared by Swift and the Metal shaders. Change them here and both sides follow.
#ifndef ShaderTypes_h
#define ShaderTypes_h

#include <simd/simd.h>

#define STAGE_MAX_LIGHTS 16
#define STAGE_MAX_SHADOWS 10
#define STAGE_MAX_METERS 32
#define STAGE_MAX_BONES 96
#define STAGE_REFLECTION_MIPS 6

// LightUniforms.direction.w
#define LIGHT_KIND_PANEL 0
#define LIGHT_KIND_OMNI 1
#define LIGHT_KIND_SUN 2

// MaterialUniforms.model
#define MATERIAL_STANDARD 0
#define MATERIAL_SKIN 1
#define MATERIAL_HAIR 2
#define MATERIAL_EYE 3
#define MATERIAL_FABRIC 4
#define MATERIAL_GLASS 5
#define MATERIAL_EMISSIVE 6
#define MATERIAL_GROUND 7
// A painted view beyond the set: one picture by daylight, and one of what glows after dark.
#define MATERIAL_BACKING 8
#define MATERIAL_MIRROR 9

// MaterialUniforms.maps
#define MAP_BASE 1
#define MAP_NORMAL 2
#define MAP_SURFACE 4

// FrameUniforms.flags
#define FRAME_HAS_PROBES 1
#define FRAME_HAS_SKY 2
#define FRAME_HAS_REFLECTIONS 4
#define FRAME_CAPTURE 8
#define FRAME_HAS_MIRROR 16

typedef struct {
    matrix_float4x4 view;
    matrix_float4x4 viewProjection;
    matrix_float4x4 inverseViewProjection;
    matrix_float4x4 steadyViewProjection;   // without anti-aliasing jitter
    matrix_float4x4 previousViewProjection; // without anti-aliasing jitter
    vector_float4 cameraPosition;           // w: seconds
    vector_float4 cameraForward;            // w: near plane
    vector_float4 probeOrigin;              // w: 1 / spacing
    vector_float4 probeCount;               // w: scale from probe units to exposed units
    vector_float4 reflectionCentre;         // w: scale from capture units to exposed units
    vector_float4 reflectionMin;
    vector_float4 reflectionMax;
    vector_float4 ambient;                  // exposed, used where there are no probes
    vector_float4 haze;                     // rgb scatter colour, w density per metre
    vector_float4 sunDirection;             // xyz towards the sun, w: exposed sky scale
    vector_float4 beyond;                   // rgb: a white wall outdoors in open shade, exposed, w: how dark it is out there, 0 to 1
    vector_float4 mirrorPlane;              // only what is in front of it is drawn; zero draws everything
    vector_float4 roomLow;                  // a set inside a studio hall, w: 1 when there is a hall
    vector_float4 roomHigh;
    vector_float4 hallLight;                // rgb: what comes back from the walls of the hall, exposed
    vector_float2 resolution;
    float exposure;
    float frameIndex;
    float hazeAnisotropy;
    float hazeHeight;
    float wetness;
    int lightCount;
    int flags;
    float mipBias;
    float skinScatter;
} FrameUniforms;

typedef struct {
    vector_float4 position;     // w: range in metres
    vector_float4 radiance;     // rgb exposed luminance of the glowing face, w: volumetric gain
    vector_float4 direction;    // xyz the way it points, w: LIGHT_KIND_*
    vector_float4 right;        // unit axis, w: half width
    vector_float4 up;           // unit axis, w: half height
    vector_float4 beam;         // cosine of inner and outer angle, z: how much of a highlight it makes, w: grid tightness
    vector_float4 shadow;       // x: slice or -1, y: near, z: far, w: projection scale
    matrix_float4x4 shadowMatrix;
} LightUniforms;

typedef struct {
    vector_float4 baseColor;    // w: opacity
    vector_float4 emissive;     // cd/m²
    vector_float4 uv;           // scale xy, offset zw
    float roughness;
    float metallic;
    float normalScale;
    float alphaCutoff;
    int model;
    int maps;
    float specular;
    float wetResponse;
    unsigned int lights;        // one bit for every light that can reach the thing it is drawn on
    float missing;              // how much of it is left out, so that one can see past whoever stands before the eye
} MaterialUniforms;

typedef struct {
    matrix_float4x4 model;
    matrix_float4x4 previousModel;
    vector_float4 tint;         // rgb multiplies base colour, w: emissive multiplier
} InstanceUniforms;

typedef struct {                // 28 bytes
    float px, py, pz;
    unsigned int normal;        // unit vector, see unpackDirection
    unsigned int tangent;       // the spare bits hold the bitangent sign
    float u, v;
} StageVertex;

typedef struct {                // 36 bytes
    float px, py, pz;
    unsigned int normal;        // the spare bits say how little light gets there, 0 for open skin to 3 for the back of a mouth
    unsigned int tangent;
    float u, v;
    unsigned int joints;        // four 8-bit indices
    unsigned int weights;       // four 8-bit unorm weights
} SkinnedVertex;

typedef struct {
    unsigned int vertexCount;
    unsigned int morphStart;    // first vertex that has a morph delta
    unsigned int morphCount;
    unsigned int padding;
} SkinUniforms;

typedef struct {
    vector_float4 position;     // w: area in m²
    vector_float4 normal;       // w: self-illumination, cd/m²
    vector_float4 albedo;
} Surfel;

typedef struct {
    unsigned int surfelCount;
    unsigned int probeCount;
    unsigned int raysPerProbe;
    unsigned int phase;
    vector_float4 skyColor;     // cd/m² scaled to probe units, w: blend with last result
    vector_float4 groundColor;
} RadiosityUniforms;

typedef struct {
    vector_float4 position;
    vector_float4 normal;
} MeterPoint;

typedef struct {
    vector_float4 direct;       // rgb illuminance, w: luminance-weighted total including bounce
    vector_float4 bounce;       // rgb illuminance from probes
    float perLight[STAGE_MAX_LIGHTS];
} MeterReading;

typedef struct {
    matrix_float4x4 reprojection;   // current jittered clip to previous clip
    vector_float2 resolution;
    vector_float2 texel;
    vector_float2 jitter;           // in pixels
    float historyWeight;
    float exposureRatio;
    float nearPlane;
    float frameIndex;
    float strength;
    float radius;
} ScreenUniforms;

typedef struct {
    vector_float2 resolution;
    vector_float2 texel;
    float nearPlane;
    float focusDistance;        // m
    float blurScale;            // pixels of blur per unit |1 - focus / distance|
    float maxBlur;              // pixels
    float blades;
    float bladeRotation;
    float squeeze;              // horizontal shrink of the bokeh, 1 for spherical lenses
    float catsEye;              // optical vignetting towards the edges, 0...1
    float edgeBrightness;       // soap-bubble look of older glass
    float shutter;              // share of the frame time the shutter is open
    float maxStreak;            // pixels
    float frameIndex;
    int taps;
} LensUniforms;

typedef struct {
    matrix_float4x4 whiteBalance;       // upper 3x3
    vector_float4 lift;
    vector_float4 gamma;
    vector_float4 gain;
    vector_float4 balance;              // log-space offset rgb, w: exposure multiplier
    vector_float4 lookShadow;           // log-space tint rgb, w: black level
    vector_float4 lookHighlight;        // log-space tint rgb, w: white softness
    vector_float4 lookMix;              // saturation, contrast, hue separation, strength
    vector_float4 dye;                  // the dye a whole print has lain in, rgb, w: how far green and blue share one strip
    vector_float4 paint;                // the colour somebody has put on the print where a cloth is deep red, w: how strongly
    vector_float4 frameRect;            // the recorded frame inside the rendered image, uv min and size
    vector_float4 crop;                 // the part of the rendered image to show, uv min and size
    vector_float4 plate;                // background plate: exposure, blur, black lift, scale
    vector_float2 resolution;
    vector_float2 outputResolution;
    float contrast;
    float saturation;
    float noise;                        // read noise, in linear units at middle grey scale
    float shotNoise;
    float clip;                         // sensor saturation, linear
    float vignette;
    float distortion;
    float aberration;
    float bloom;
    float halation;
    float streak;
    float diffusion;
    float grain;
    float grainSize;
    float frameIndex;
    float fade;
    float flare;
    float flicker;
    float squeezePreview;               // 1 shows the picture squeezed, as recorded
    float outsideDim;                   // brightness of the look-around area outside the frame
    int view;                           // MonitorView
    int tools;                          // MonitorTools bits
    float zebraLevel;
    float peakingStrength;
    float keyStrength;                  // chroma key amount for compositing
    float keyTolerance;
    float keySpill;
    float keySoftness;
    float headroom;                     // how many times brighter than white the screen can go, 1 on an ordinary one
    float eye;                          // how much an eye evens out what is far too bright or too dark, 0 for a camera
} LabUniforms;

typedef struct {
    vector_float4 sun;      // xyz towards the sun, w: illuminance above the atmosphere in thousands of lux
    vector_float4 night;    // rgb glow in thousands of cd/m², w: cloud cover
} SkyUniforms;

typedef struct {
    unsigned int face;
    float roughness;
    unsigned int samples;
    unsigned int size;
} PrefilterUniforms;

typedef struct {
    float streak;
    float ghosts;
    float threshold;
    float aspect;
} FlareUniforms;

#define MONITOR_GRADED 0
#define MONITOR_LOG 1
#define MONITOR_FALSE_COLOR 2
#define MONITOR_BLACK_AND_WHITE 3
#define MONITOR_MATTE 4

#define TOOL_ZEBRA 1
#define TOOL_PEAKING 2

#endif
