pub enum Canvas {
    Portrait,
    Landscape,
}

impl Canvas {
    pub fn dimensions(self) -> (u32, u32) {
        match self {
            Canvas::Portrait => (1080, 1920),
            Canvas::Landscape => (1920, 1080),
        }
    }
}

pub fn live_rtmp(canvas: Canvas, rtmp_url: &str) -> String {
    let (w, h) = canvas.dimensions();
    format!(
        "appsrc name=camera ! videoconvert ! video/x-raw,width={w},height={h} ! \
         compositor name=mix ! videoconvert ! androidmedia amcvidenc ! h264parse ! \
         flvmux streamable=true ! rtmp2sink location={rtmp_url}"
    )
}
