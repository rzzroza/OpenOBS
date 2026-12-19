use openobs_core::{pick_h264_encoder, Canvas};

#[test]
fn prefers_hardware_h264_encoder_when_available() {
    let available = ["x264enc", "amcvidenc", "openh264enc"];
    assert_eq!(pick_h264_encoder(&available), Some("amcvidenc"));
}

#[test]
fn falls_back_to_software_encoder_without_hardware() {
    let available = ["x264enc", "openh264enc"];
    assert_eq!(pick_h264_encoder(&available), Some("x264enc"));
}

#[test]
fn returns_none_when_no_h264_encoder_exists() {
    assert_eq!(pick_h264_encoder(&["vpxenc"]), None);
}

#[test]
fn live_camera_graph_has_queue_before_encoder() {
    let desc = openobs_core::live_rtmp(Canvas::Portrait, "rtmp://example/live");
    assert!(desc.contains("queue"), "queue after camera source: {desc}");
    assert!(desc.contains("h264parse"), "h264 parse: {desc}");
}
