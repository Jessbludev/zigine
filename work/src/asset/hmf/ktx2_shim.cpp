// Interfaz C mínima sobre el transcodificador de Basis Universal.
#include "basisu_transcoder.h"
#include <mutex>

static bool open(basist::ktx2_transcoder& t, const void* data, uint32_t len) {
    static std::once_flag once;
    std::call_once(once, [] { basist::basisu_transcoder_init(); });
    return t.init(data, len) && t.start_transcoding();
}

extern "C" int hmf_ktx2_level(const void* data, uint32_t len, uint32_t level, uint32_t* w, uint32_t* h, uint32_t* levels) {
    basist::ktx2_transcoder t;
    basist::ktx2_image_level_info info;
    if (!open(t, data, len) || level >= t.get_levels() || !t.get_image_level_info(info, level, 0, 0)) return 0;
    *w = info.m_orig_width;
    *h = info.m_orig_height;
    *levels = t.get_levels();
    return 1;
}

// units: bloques 4x4 (BC7/ASTC) o píxeles (RGBA8) que caben en out.
extern "C" int hmf_ktx2_transcode(const void* data, uint32_t len, uint32_t level, uint32_t format, void* out, uint32_t units) {
    basist::ktx2_transcoder t;
    if (!open(t, data, len) || level >= t.get_levels()) return 0;
    return t.transcode_image_level(level, 0, 0, out, units, static_cast<basist::transcoder_texture_format>(format)) ? 1 : 0;
}
