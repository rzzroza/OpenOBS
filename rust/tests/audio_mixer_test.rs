use openobs_core::{audio_mixer, Channel};

#[test]
fn audio_mixer_links_mic_and_internal_audio_with_per_channel_volume() {
    let channels = [
        Channel { name: "mic", volume: 1.0 },
        Channel { name: "internal", volume: 0.5 },
    ];
    let desc = audio_mixer(&channels, "rtmp://example/live", "/tmp/out.mp4");

    assert!(desc.contains("appsrc name=mic"), "mic src: {desc}");
    assert!(desc.contains("appsrc name=internal"), "internal src: {desc}");
    assert!(desc.contains("audiomixer name=amix"), "mixer: {desc}");
    assert!(desc.contains("volume volume=0.5"), "channel volume: {desc}");
}

#[test]
fn audio_mixer_tees_encoded_audio_to_rtmp_and_mp4() {
    let desc = audio_mixer(&[], "rtmp://example/live", "/tmp/out.mp4");

    assert!(desc.contains("tee name=t"), "tee: {desc}");
    assert!(desc.contains("rtmp2sink location=rtmp://example/live"), "rtmp: {desc}");
    assert!(desc.contains("mp4mux"), "mp4 mux: {desc}");
    assert!(desc.contains("filesink location=/tmp/out.mp4"), "file: {desc}");
}
