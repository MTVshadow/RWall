#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#include <libavcodec/avcodec.h>
#include <libavformat/avformat.h>
#include <libavutil/hwcontext.h>
#include <libavutil/imgutils.h>
#include <libavutil/pixdesc.h>
#include <libswscale/swscale.h>

typedef uint8_t *(*RWallAllocFn)(size_t len, void *ctx);

typedef struct RWallVideoFrame {
    uint32_t width;
    uint32_t height;
    uint32_t duration_ms;
    uint32_t color_flags; /* bit0: full_range, bit1: bt601 (0 = bt709) */
    uint32_t format;      /* 1 = YUV420P (Y+U+V), 2 = NV12 (Y+interleaved UV) */
    uint8_t *data;        /* contiguous Y + U + V (fmt=1) or Y + UV (fmt=2) */
    size_t data_len;
} RWallVideoFrame;

typedef struct RWallVideoDecoder {
    AVFormatContext *fmt_ctx;
    AVCodecContext *codec_ctx;
    AVBufferRef *hw_device_ctx;
    enum AVPixelFormat hw_pix_fmt;
    int video_stream_idx;
    int using_hwaccel;
    int eof_sent;

    AVPacket *pkt;
    AVFrame *frame;
    AVFrame *sw_frame;

    struct SwsContext *sws_ctx;
    int sws_src_w;
    int sws_src_h;
    int sws_src_fmt;
    int sws_dst_w;
    int sws_dst_h;

    uint32_t default_frame_ms;
    int64_t last_pts;
    int has_last_pts;
    AVRational time_base;
} RWallVideoDecoder;

static enum AVPixelFormat select_hw_format(AVCodecContext *ctx, const enum AVPixelFormat *pix_fmts) {
    RWallVideoDecoder *dec = (RWallVideoDecoder *)ctx->opaque;
    for (const enum AVPixelFormat *p = pix_fmts; *p != AV_PIX_FMT_NONE; ++p) {
        if (dec && *p == dec->hw_pix_fmt) {
            dec->using_hwaccel = 1;
            return *p;
        }
    }
    if (dec) {
        dec->using_hwaccel = 0;
    }
    /* Fallback to first non-hardware pixel format if HW backend rejects this stream. */
    for (const enum AVPixelFormat *p = pix_fmts; *p != AV_PIX_FMT_NONE; ++p) {
        const AVPixFmtDescriptor *desc = av_pix_fmt_desc_get(*p);
        if (desc && !(desc->flags & AV_PIX_FMT_FLAG_HWACCEL)) {
            return *p;
        }
    }
    return pix_fmts[0];
}

int rwall_video_is_hwaccel(const RWallVideoDecoder *dec) {
    return dec ? dec->using_hwaccel : 0;
}

static uint32_t compute_color_flags(const AVFrame *f) {
    uint32_t flags = 0;
    if (f->color_range == AVCOL_RANGE_JPEG) {
        flags |= 1u; /* full range */
    }
    if (f->colorspace == AVCOL_SPC_BT470BG ||
        f->colorspace == AVCOL_SPC_SMPTE170M ||
        f->colorspace == AVCOL_SPC_SMPTE240M ||
        (f->colorspace == AVCOL_SPC_UNSPECIFIED && f->height < 720)) {
        flags |= 2u; /* BT.601 */
    }
    return flags;
}

static int extract_yuv420p(
    RWallVideoDecoder *dec,
    const AVFrame *src,
    RWallVideoFrame *out,
    RWallAllocFn alloc_fn,
    void *alloc_ctx
) {
    int dst_w = src->width & ~1;
    int dst_h = src->height & ~1;
    if (dst_w < 2 || dst_h < 2) {
        return -1;
    }

    const int max_dim = 8192;
    if (dst_w > max_dim || dst_h > max_dim) {
        double scale = (dst_w > dst_h) ? ((double)max_dim / dst_w) : ((double)max_dim / dst_h);
        dst_w = ((int)(dst_w * scale)) & ~1;
        dst_h = ((int)(dst_h * scale)) & ~1;
        if (dst_w < 2) dst_w = 2;
        if (dst_h < 2) dst_h = 2;
    }
    if (src->format == AV_PIX_FMT_NONE) {
        return -1;
    }

    size_t y_size = (size_t)dst_w * (size_t)dst_h;
    size_t uv_w = (size_t)(dst_w / 2);
    size_t uv_h = (size_t)(dst_h / 2);
    size_t uv_size = uv_w * uv_h;
    size_t total_size = y_size + uv_size * 2;

    uint8_t *buf = alloc_fn ? alloc_fn(total_size, alloc_ctx) : (uint8_t *)malloc(total_size);
    if (!buf) {
        return -1;
    }

    uint8_t *dst_y = buf;
    uint8_t *dst_u = buf + y_size;
    uint8_t *dst_v = dst_u + uv_size;

    if (dst_w == src->width && dst_h == src->height &&
        (src->format == AV_PIX_FMT_YUV420P || src->format == AV_PIX_FMT_YUVJ420P) &&
        src->linesize[0] >= dst_w &&
        src->linesize[1] >= (int)uv_w &&
        src->linesize[2] >= (int)uv_w) {
        /* Fast path 1: native YUV420P (zero swscale!) */
        if (src->linesize[0] == dst_w) {
            memcpy(dst_y, src->data[0], y_size);
        } else {
            for (int row = 0; row < dst_h; ++row) {
                memcpy(dst_y + (size_t)row * (size_t)dst_w,
                       src->data[0] + (size_t)row * (size_t)src->linesize[0],
                       (size_t)dst_w);
            }
        }
        if (src->linesize[1] == (int)uv_w) {
            memcpy(dst_u, src->data[1], uv_size);
        } else {
            for (size_t row = 0; row < uv_h; ++row) {
                memcpy(dst_u + row * uv_w,
                       src->data[1] + row * (size_t)src->linesize[1],
                       uv_w);
            }
        }
        if (src->linesize[2] == (int)uv_w) {
            memcpy(dst_v, src->data[2], uv_size);
        } else {
            for (size_t row = 0; row < uv_h; ++row) {
                memcpy(dst_v + row * uv_w,
                       src->data[2] + row * (size_t)src->linesize[2],
                       uv_w);
            }
        }
        out->format = 1;
    } else if (dst_w == src->width && dst_h == src->height &&
               src->format == AV_PIX_FMT_NV12 &&
               src->linesize[0] >= dst_w &&
               src->linesize[1] >= dst_w) {
        /* Fast path 2: zero-conversion native NV12 pass-through (Y as R8 + interleaved UV as RG8 on GPU!) */
        if (src->linesize[0] == dst_w) {
            memcpy(dst_y, src->data[0], y_size);
        } else {
            for (int row = 0; row < dst_h; ++row) {
                memcpy(dst_y + (size_t)row * (size_t)dst_w,
                       src->data[0] + (size_t)row * (size_t)src->linesize[0],
                       (size_t)dst_w);
            }
        }
        uint8_t *dst_uv = buf + y_size;
        size_t uv_plane_bytes = (size_t)dst_w * uv_h;
        if (src->linesize[1] == dst_w) {
            memcpy(dst_uv, src->data[1], uv_plane_bytes);
        } else {
            for (size_t row = 0; row < uv_h; ++row) {
                memcpy(dst_uv + row * (size_t)dst_w,
                       src->data[1] + row * (size_t)src->linesize[1],
                       (size_t)dst_w);
            }
        }
        out->format = 2;
    } else {
        /* Fallback path: 10-bit / YUV444 / RGB / odd dimensions -> YUV420P via swscale */
        if (!dec->sws_ctx ||
            dec->sws_src_w != src->width ||
            dec->sws_src_h != src->height ||
            dec->sws_src_fmt != src->format ||
            dec->sws_dst_w != dst_w ||
            dec->sws_dst_h != dst_h) {
            if (dec->sws_ctx) {
                sws_freeContext(dec->sws_ctx);
            }
            dec->sws_ctx = sws_getContext(
                src->width, src->height, (enum AVPixelFormat)src->format,
                dst_w, dst_h, AV_PIX_FMT_YUV420P,
                SWS_BILINEAR, NULL, NULL, NULL
            );
            if (!dec->sws_ctx) {
                if (!alloc_fn) {
                    free(buf);
                }
                return -1;
            }
            dec->sws_src_w = src->width;
            dec->sws_src_h = src->height;
            dec->sws_src_fmt = src->format;
            dec->sws_dst_w = dst_w;
            dec->sws_dst_h = dst_h;
        }

        uint8_t *dst_planes[4] = { dst_y, dst_u, dst_v, NULL };
        int dst_linesizes[4] = { dst_w, (int)uv_w, (int)uv_w, 0 };
        sws_scale(dec->sws_ctx,
                  (const uint8_t *const *)src->data,
                  src->linesize,
                  0,
                  src->height,
                  dst_planes,
                  dst_linesizes);
        out->format = 1;
    }

    out->width = (uint32_t)dst_w;
    out->height = (uint32_t)dst_h;
    out->color_flags = compute_color_flags(src);
    out->data = buf;
    out->data_len = total_size;
    return 0;
}

static int try_init_hw_backend(
    RWallVideoDecoder *dec,
    const AVCodec *codec,
    enum AVHWDeviceType dev_type
) {
    enum AVPixelFormat found_fmt = AV_PIX_FMT_NONE;
    for (int i = 0;; ++i) {
        const AVCodecHWConfig *cfg = avcodec_get_hw_config(codec, i);
        if (!cfg) {
            break;
        }
        if ((cfg->methods & AV_CODEC_HW_CONFIG_METHOD_HW_DEVICE_CTX) &&
            cfg->device_type == dev_type) {
            found_fmt = cfg->pix_fmt;
            break;
        }
    }
    if (found_fmt == AV_PIX_FMT_NONE) {
        return 0;
    }

    int created = 0;
    if (dev_type == AV_HWDEVICE_TYPE_VAAPI) {
        static const char *const kDrmNodes[] = { NULL, "/dev/dri/renderD128", "/dev/dri/renderD129" };
        for (size_t n = 0; n < sizeof(kDrmNodes) / sizeof(kDrmNodes[0]); ++n) {
            if (av_hwdevice_ctx_create(&dec->hw_device_ctx, dev_type, kDrmNodes[n], NULL, 0) >= 0) {
                created = 1;
                break;
            }
            dec->hw_device_ctx = NULL;
        }
    } else {
        if (av_hwdevice_ctx_create(&dec->hw_device_ctx, dev_type, NULL, NULL, 0) >= 0) {
            created = 1;
        } else {
            dec->hw_device_ctx = NULL;
        }
    }

    if (!created) {
        return 0;
    }

    dec->hw_pix_fmt = found_fmt;
    dec->codec_ctx->hw_device_ctx = av_buffer_ref(dec->hw_device_ctx);
    dec->codec_ctx->opaque = dec;
    dec->codec_ctx->get_format = select_hw_format;
    dec->using_hwaccel = 1;
    return 1;
}

static void init_hwaccel_if_supported(RWallVideoDecoder *dec, const AVCodec *codec) {
    dec->hw_pix_fmt = AV_PIX_FMT_NONE;
    dec->using_hwaccel = 0;

    /* Cascade across native Linux GPU video decoders:
     *  1. VA-API (AMD amdgpu, Intel i915/xe, or nvidia-vaapi-driver)
     *  2. CUDA / NVDEC (native NVIDIA proprietary / nvidia-open)
     *  3. VDPAU (older NVIDIA GPUs)
     * Falls back seamlessly to multi-threaded CPU decoding if unavailable. */
    static const enum AVHWDeviceType kBackends[] = {
        AV_HWDEVICE_TYPE_VAAPI,
        AV_HWDEVICE_TYPE_CUDA,
        AV_HWDEVICE_TYPE_VDPAU,
    };
    for (size_t i = 0; i < sizeof(kBackends) / sizeof(kBackends[0]); ++i) {
        if (try_init_hw_backend(dec, codec, kBackends[i])) {
            return;
        }
    }
}

void rwall_video_close(RWallVideoDecoder *dec);

RWallVideoDecoder *rwall_video_open(const char *path, int enable_hwaccel, int *out_using_hwaccel) {
    if (!path) {
        return NULL;
    }

    av_log_set_level(AV_LOG_ERROR);

    RWallVideoDecoder *dec = (RWallVideoDecoder *)calloc(1, sizeof(RWallVideoDecoder));
    if (!dec) {
        return NULL;
    }
    dec->video_stream_idx = -1;
    dec->hw_pix_fmt = AV_PIX_FMT_NONE;

    if (avformat_open_input(&dec->fmt_ctx, path, NULL, NULL) < 0) {
        rwall_video_close(dec);
        return NULL;
    }

    if (avformat_find_stream_info(dec->fmt_ctx, NULL) < 0) {
        rwall_video_close(dec);
        return NULL;
    }

    const AVCodec *codec = NULL;
    int stream_idx = av_find_best_stream(dec->fmt_ctx, AVMEDIA_TYPE_VIDEO, -1, -1, &codec, 0);
    if (stream_idx < 0 || !codec) {
        rwall_video_close(dec);
        return NULL;
    }

    dec->video_stream_idx = stream_idx;

    /* Discard audio / subtitle streams so we do zero unnecessary demuxing. */
    for (unsigned i = 0; i < dec->fmt_ctx->nb_streams; ++i) {
        if ((int)i != stream_idx) {
            dec->fmt_ctx->streams[i]->discard = AVDISCARD_ALL;
        }
    }

    AVStream *stream = dec->fmt_ctx->streams[stream_idx];
    dec->time_base = stream->time_base;

    AVRational fr = av_guess_frame_rate(dec->fmt_ctx, stream, NULL);
    if (fr.num > 0 && fr.den > 0) {
        double fps = av_q2d(fr);
        if (fps > 1.0 && fps <= 240.0) {
            dec->default_frame_ms = (uint32_t)(1000.0 / fps + 0.5);
        } else {
            dec->default_frame_ms = 33;
        }
    } else {
        dec->default_frame_ms = 33;
    }

    dec->codec_ctx = avcodec_alloc_context3(codec);
    if (!dec->codec_ctx) {
        rwall_video_close(dec);
        return NULL;
    }

    if (avcodec_parameters_to_context(dec->codec_ctx, stream->codecpar) < 0) {
        rwall_video_close(dec);
        return NULL;
    }

    dec->codec_ctx->thread_count = 0; /* auto multi-threaded fallback if SW decoding */
    if (enable_hwaccel) {
        init_hwaccel_if_supported(dec, codec);
    }

    if (avcodec_open2(dec->codec_ctx, codec, NULL) < 0) {
        if (dec->using_hwaccel) {
            avcodec_free_context(&dec->codec_ctx);
            av_buffer_unref(&dec->hw_device_ctx);
            dec->using_hwaccel = 0;
            dec->hw_pix_fmt = AV_PIX_FMT_NONE;

            dec->codec_ctx = avcodec_alloc_context3(codec);
            if (!dec->codec_ctx ||
                avcodec_parameters_to_context(dec->codec_ctx, stream->codecpar) < 0) {
                rwall_video_close(dec);
                return NULL;
            }
            dec->codec_ctx->thread_count = 0;
            if (avcodec_open2(dec->codec_ctx, codec, NULL) < 0) {
                rwall_video_close(dec);
                return NULL;
            }
        } else {
            rwall_video_close(dec);
            return NULL;
        }
    }

    dec->pkt = av_packet_alloc();
    dec->frame = av_frame_alloc();
    dec->sw_frame = av_frame_alloc();
    if (!dec->pkt || !dec->frame || !dec->sw_frame) {
        rwall_video_close(dec);
        return NULL;
    }

    if (out_using_hwaccel) {
        *out_using_hwaccel = dec->using_hwaccel;
    }
    return dec;
}

static uint32_t compute_frame_duration_ms(RWallVideoDecoder *dec, const AVFrame *f) {
    uint32_t dur = dec->default_frame_ms;

    if (f->duration > 0 && dec->time_base.den > 0) {
        double ms = (double)f->duration * av_q2d(dec->time_base) * 1000.0;
        if (ms >= 8.0 && ms <= 500.0) {
            dur = (uint32_t)(ms + 0.5);
        }
    } else if (f->best_effort_timestamp != AV_NOPTS_VALUE && dec->time_base.den > 0) {
        if (dec->has_last_pts && f->best_effort_timestamp > dec->last_pts) {
            double ms = (double)(f->best_effort_timestamp - dec->last_pts) *
                        av_q2d(dec->time_base) * 1000.0;
            if (ms >= 8.0 && ms <= 500.0) {
                dur = (uint32_t)(ms + 0.5);
            }
        }
        dec->last_pts = f->best_effort_timestamp;
        dec->has_last_pts = 1;
    }

    return dur < 8 ? 8 : dur;
}

/*
 * Decodes next video frame directly into memory supplied by `alloc_fn` (zero extra copy).
 * Returns:
 *   1 = frame decoded into `out`
 *   0 = EOF reached (caller may call rwall_video_rewind to loop)
 *  -1 = error
 */
int rwall_video_next_frame(
    RWallVideoDecoder *dec,
    RWallVideoFrame *out,
    RWallAllocFn alloc_fn,
    void *alloc_ctx
) {
    if (!dec || !out) {
        return -1;
    }
    memset(out, 0, sizeof(*out));

    while (1) {
        int ret = avcodec_receive_frame(dec->codec_ctx, dec->frame);
        if (ret == 0) {
            const AVFrame *usable = dec->frame;
            int transferred = 0;
            if (dec->hw_pix_fmt != AV_PIX_FMT_NONE && dec->frame->format == dec->hw_pix_fmt) {
                av_frame_unref(dec->sw_frame);
                if (av_hwframe_transfer_data(dec->sw_frame, dec->frame, 0) < 0) {
                    av_frame_unref(dec->frame);
                    return -1;
                }
                dec->sw_frame->best_effort_timestamp = dec->frame->best_effort_timestamp;
                dec->sw_frame->duration = dec->frame->duration;
                dec->sw_frame->color_range = dec->frame->color_range;
                dec->sw_frame->colorspace = dec->frame->colorspace;
                usable = dec->sw_frame;
                transferred = 1;
            }

            int rc = extract_yuv420p(dec, usable, out, alloc_fn, alloc_ctx);
            if (rc == 0) {
                out->duration_ms = compute_frame_duration_ms(dec, usable);
            }
            /* Release both HW and SW frame buffers immediately so idle/paused RAM stays minimal. */
            if (transferred) {
                av_frame_unref(dec->sw_frame);
            }
            av_frame_unref(dec->frame);
            return rc == 0 ? 1 : -1;
        } else if (ret == AVERROR_EOF) {
            return 0;
        } else if (ret != AVERROR(EAGAIN)) {
            return -1;
        }

        if (dec->eof_sent) {
            return 0;
        }

        int read_rc = av_read_frame(dec->fmt_ctx, dec->pkt);
        if (read_rc < 0) {
            dec->eof_sent = 1;
            int flush_rc = avcodec_send_packet(dec->codec_ctx, NULL);
            if (flush_rc < 0 && flush_rc != AVERROR_EOF) {
                return -1;
            }
            continue;
        }

        if (dec->pkt->stream_index == dec->video_stream_idx) {
            int send_rc = avcodec_send_packet(dec->codec_ctx, dec->pkt);
            av_packet_unref(dec->pkt);
            if (send_rc < 0 && send_rc != AVERROR(EAGAIN)) {
                return -1;
            }
        } else {
            av_packet_unref(dec->pkt);
        }
    }
}

int rwall_video_rewind(RWallVideoDecoder *dec) {
    if (!dec || !dec->fmt_ctx || !dec->codec_ctx) {
        return -1;
    }
    dec->has_last_pts = 0;
    dec->last_pts = 0;
    dec->eof_sent = 0;
    int rc = av_seek_frame(dec->fmt_ctx, dec->video_stream_idx, 0, AVSEEK_FLAG_BACKWARD);
    if (rc < 0) {
        rc = av_seek_frame(dec->fmt_ctx, -1, 0, AVSEEK_FLAG_BACKWARD);
    }
    avcodec_flush_buffers(dec->codec_ctx);
    return rc < 0 ? -1 : 0;
}

void rwall_video_free_frame(RWallVideoFrame *frame) {
    if (frame && frame->data) {
        free(frame->data);
        frame->data = NULL;
        frame->data_len = 0;
    }
}

void rwall_video_close(RWallVideoDecoder *dec) {
    if (!dec) {
        return;
    }
    if (dec->sws_ctx) {
        sws_freeContext(dec->sws_ctx);
    }
    if (dec->sw_frame) {
        av_frame_free(&dec->sw_frame);
    }
    if (dec->frame) {
        av_frame_free(&dec->frame);
    }
    if (dec->pkt) {
        av_packet_free(&dec->pkt);
    }
    if (dec->codec_ctx) {
        avcodec_free_context(&dec->codec_ctx);
    }
    if (dec->hw_device_ctx) {
        av_buffer_unref(&dec->hw_device_ctx);
    }
    if (dec->fmt_ctx) {
        avformat_close_input(&dec->fmt_ctx);
    }
    free(dec);
}

/*
 * Fast single-frame thumbnail extractor for videos: decodes the first valid frame
 * (seeking slightly forward if duration allows so black intro frames are skipped)
 * and converts directly into a scaled RGB24 buffer supplied by `alloc_fn`.
 */
int rwall_video_extract_thumb_rgb(
    const char *path,
    uint32_t max_dim,
    RWallAllocFn alloc_fn,
    void *alloc_ctx,
    uint32_t *out_w,
    uint32_t *out_h
) {
    if (!path || !alloc_fn || !out_w || !out_h || max_dim < 16) {
        return -1;
    }
    *out_w = 0;
    *out_h = 0;

    av_log_set_level(AV_LOG_ERROR);
    AVFormatContext *fmt = NULL;
    if (avformat_open_input(&fmt, path, NULL, NULL) < 0) {
        return -1;
    }
    if (avformat_find_stream_info(fmt, NULL) < 0) {
        avformat_close_input(&fmt);
        return -1;
    }
    const AVCodec *codec = NULL;
    int stream_idx = av_find_best_stream(fmt, AVMEDIA_TYPE_VIDEO, -1, -1, &codec, 0);
    if (stream_idx < 0 || !codec) {
        avformat_close_input(&fmt);
        return -1;
    }
    for (unsigned i = 0; i < fmt->nb_streams; ++i) {
        if ((int)i != stream_idx) {
            fmt->streams[i]->discard = AVDISCARD_ALL;
        }
    }

    AVCodecContext *cctx = avcodec_alloc_context3(codec);
    if (!cctx || avcodec_parameters_to_context(cctx, fmt->streams[stream_idx]->codecpar) < 0) {
        if (cctx) avcodec_free_context(&cctx);
        avformat_close_input(&fmt);
        return -1;
    }
    cctx->thread_count = 2;
    if (avcodec_open2(cctx, codec, NULL) < 0) {
        avcodec_free_context(&cctx);
        avformat_close_input(&fmt);
        return -1;
    }

    /* Seek to ~10% (capped at 2s) to avoid pure-black fade-in frames when possible. */
    if (fmt->duration > 2 * AV_TIME_BASE) {
        int64_t seek_ts = fmt->duration / 10;
        if (seek_ts > 2 * AV_TIME_BASE) seek_ts = 2 * AV_TIME_BASE;
        av_seek_frame(fmt, -1, seek_ts, AVSEEK_FLAG_BACKWARD);
        avcodec_flush_buffers(cctx);
    }

    AVPacket *pkt = av_packet_alloc();
    AVFrame *frame = av_frame_alloc();
    int got_frame = 0;
    if (pkt && frame) {
        for (int tries = 0; tries < 96 && !got_frame; ++tries) {
            int r = av_read_frame(fmt, pkt);
            if (r < 0) {
                avcodec_send_packet(cctx, NULL);
                if (avcodec_receive_frame(cctx, frame) == 0) {
                    got_frame = 1;
                }
                break;
            }
            if (pkt->stream_index == stream_idx) {
                if (avcodec_send_packet(cctx, pkt) >= 0) {
                    if (avcodec_receive_frame(cctx, frame) == 0) {
                        got_frame = 1;
                    }
                }
            }
            av_packet_unref(pkt);
        }
    }

    int rc = -1;
    if (got_frame && frame->width > 0 && frame->height > 0 &&
        frame->width <= 16384 && frame->height <= 16384 &&
        frame->format != AV_PIX_FMT_NONE) {
        int dst_w = frame->width;
        int dst_h = frame->height;
        if ((uint32_t)dst_w > max_dim || (uint32_t)dst_h > max_dim) {
            double sc = (dst_w > dst_h) ? ((double)max_dim / dst_w) : ((double)max_dim / dst_h);
            dst_w = (int)(dst_w * sc + 0.5);
            dst_h = (int)(dst_h * sc + 0.5);
            if (dst_w < 2) dst_w = 2;
            if (dst_h < 2) dst_h = 2;
        }
        struct SwsContext *sws = sws_getContext(
            frame->width, frame->height, (enum AVPixelFormat)frame->format,
            dst_w, dst_h, AV_PIX_FMT_RGB24,
            SWS_BILINEAR, NULL, NULL, NULL
        );
        if (sws) {
            size_t total = (size_t)dst_w * (size_t)dst_h * 3;
            uint8_t *buf = alloc_fn(total, alloc_ctx);
            if (buf) {
                uint8_t *dst_planes[4] = { buf, NULL, NULL, NULL };
                int dst_lines[4] = { dst_w * 3, 0, 0, 0 };
                sws_scale(sws, (const uint8_t *const *)frame->data, frame->linesize,
                          0, frame->height, dst_planes, dst_lines);
                *out_w = (uint32_t)dst_w;
                *out_h = (uint32_t)dst_h;
                rc = 0;
            }
            sws_freeContext(sws);
        }
    }

    if (frame) av_frame_free(&frame);
    if (pkt) av_packet_free(&pkt);
    avcodec_free_context(&cctx);
    avformat_close_input(&fmt);
    return rc;
}
