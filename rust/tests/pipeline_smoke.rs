use openobs_core::{live_rtmp, Canvas};

#[test]
fn live_rtmp_description_has_camera_compositor_encoder_and_rtmp_sink() {
    let desc = live_rtmp(Canvas::Portrait, "rtmp://a.rtmp.youtube.com/live2");

    assert!(desc.contains("appsrc name=camera"), "camera source: {desc}");
    assert!(desc.contains("compositor name=mix"), "compositor: {desc}");
    assert!(desc.contains("flvmux"), "flv mux: {desc}");
    assert!(
        desc.contains("rtmp2sink location=rtmp://a.rtmp.youtube.com/live2"),
        "rtmp sink: {desc}"
    );
    assert!(
        desc.contains("video/x-raw,width=1080,height=1920"),
        "portrait canvas caps: {desc}"
    );
}

#[test]
fn landscape_canvas_is_1920x1080() {
    assert_eq!(Canvas::Landscape.dimensions(), (1920, 1080));
}
