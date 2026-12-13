/*
 * LTvLauncher camera fork: live RTSP background.
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 */

package com.leanbitlab.ltvL;

import android.content.Context;
import android.net.Uri;
import android.os.Handler;
import android.os.Looper;
import android.view.Surface;

import androidx.annotation.NonNull;
import androidx.media3.common.C;
import androidx.media3.common.MediaItem;
import androidx.media3.common.PlaybackException;
import androidx.media3.common.Player;
import androidx.media3.common.VideoSize;
import androidx.media3.exoplayer.DefaultLoadControl;
import androidx.media3.exoplayer.ExoPlayer;
import androidx.media3.exoplayer.rtsp.RtspMediaSource;
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory;
import androidx.media3.exoplayer.source.MediaSource;

import java.util.HashMap;
import java.util.Map;

import io.flutter.plugin.common.BinaryMessenger;
import io.flutter.plugin.common.MethodChannel;
import io.flutter.view.TextureRegistry;

/**
 * Plays one muted camera stream into a Flutter texture, drawn behind the app rows.
 * Dart calls start(url) when the home screen shows and stop() when it hides,
 * so nothing streams while another app is in front. Errors retry every 5 s.
 */
final class LiveBackgroundPlayer implements MethodChannel.MethodCallHandler {
    static final String CHANNEL = "ltvl/live_background";
    private static final long RETRY_MS = 5000;
    private static final int RTSP_TIMEOUT_MS = 8000;

    private final Context context;
    private final TextureRegistry textures;
    private final MethodChannel channel;
    private final Handler handler = new Handler(Looper.getMainLooper());

    private TextureRegistry.SurfaceTextureEntry texture;
    private Surface surface;
    private ExoPlayer player;
    private String url;

    LiveBackgroundPlayer(Context context, BinaryMessenger messenger, TextureRegistry textures) {
        this.context = context.getApplicationContext();
        this.textures = textures;
        this.channel = new MethodChannel(messenger, CHANNEL);
        channel.setMethodCallHandler(this);
    }

    @Override
    public void onMethodCall(@NonNull io.flutter.plugin.common.MethodCall call, @NonNull MethodChannel.Result result) {
        switch (call.method) {
            case "start" -> {
                String requested = call.arguments();
                if (requested == null || requested.trim().isEmpty()) {
                    result.error("NO_URL", "No camera URL", null);
                    return;
                }
                result.success(start(requested.trim()));
            }
            case "stop" -> {
                stop();
                result.success(null);
            }
            default -> result.notImplemented();
        }
    }

    private long start(String newUrl) {
        if (player != null && newUrl.equals(url)) {
            return texture.id();
        }
        stop();
        url = newUrl;
        texture = textures.createSurfaceTexture();
        surface = new Surface(texture.surfaceTexture());

        player = new ExoPlayer.Builder(context)
                .setLoadControl(new DefaultLoadControl.Builder()
                        // A live camera: start fast and keep the buffer short.
                        .setBufferDurationsMs(1000, 3000, 250, 500)
                        .build())
                .build();
        player.setVideoSurface(surface);
        player.setVolume(0f);
        player.setTrackSelectionParameters(player.getTrackSelectionParameters().buildUpon()
                .setTrackTypeDisabled(C.TRACK_TYPE_AUDIO, true)
                .build());
        player.addListener(new Player.Listener() {
            @Override
            public void onVideoSizeChanged(@NonNull VideoSize size) {
                if (size.width > 0 && size.height > 0) {
                    Map<String, Object> args = new HashMap<>();
                    args.put("width", size.width);
                    args.put("height", size.height);
                    args.put("pixelRatio", (double) size.pixelWidthHeightRatio);
                    channel.invokeMethod("videoSize", args);
                }
            }

            @Override
            public void onRenderedFirstFrame() {
                channel.invokeMethod("state", "playing");
            }

            @Override
            public void onPlaybackStateChanged(int state) {
                // A live stream that "ends" means the camera or go2rtc closed it.
                if (state == Player.STATE_ENDED) {
                    retryLater();
                }
            }

            @Override
            public void onPlayerError(@NonNull PlaybackException error) {
                retryLater();
            }
        });
        prepare();
        return texture.id();
    }

    private void prepare() {
        if (player == null) return;
        MediaItem item = MediaItem.fromUri(Uri.parse(url));
        MediaSource source = url.startsWith("rtsp://")
                ? new RtspMediaSource.Factory()
                    .setForceUseRtpTcp(true)
                    .setTimeoutMs(RTSP_TIMEOUT_MS)
                    .createMediaSource(item)
                : new DefaultMediaSourceFactory(context).createMediaSource(item);
        player.setMediaSource(source);
        player.prepare();
        player.setPlayWhenReady(true);
    }

    private void retryLater() {
        channel.invokeMethod("state", "error");
        handler.removeCallbacksAndMessages(null);
        handler.postDelayed(this::prepare, RETRY_MS);
    }

    void stop() {
        handler.removeCallbacksAndMessages(null);
        if (player != null) {
            player.release();
            player = null;
        }
        if (surface != null) {
            surface.release();
            surface = null;
        }
        if (texture != null) {
            texture.release();
            texture = null;
        }
        url = null;
    }

    void dispose() {
        stop();
        channel.setMethodCallHandler(null);
    }
}
