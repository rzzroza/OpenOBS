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

pub fn pick_h264_encoder(available: &[&str]) -> Option<&'static str> {
    let pref = ["amcvidenc", "x264enc", "openh264enc"];
    for &p in &pref {
        if available.contains(&p) {
            return Some(match p {
                "amcvidenc" => "amcvidenc",
                "x264enc" => "x264enc",
                "openh264enc" => "openh264enc",
                _ => p,
            });
        }
    }
    None
}

pub struct Layer {
    pub z: u32,
    pub x: i32,
    pub y: i32,
}

pub fn compositor_layers(layers: &[Layer]) -> String {
    let mut order: Vec<usize> = (0..layers.len()).collect();
    order.sort_by_key(|&i| layers[i].z);
    let pads: Vec<String> = order
        .iter()
        .enumerate()
        .map(|(pad, &i)| {
            let l = &layers[i];
            format!(
                "sink_{pad}::xpos={} sink_{pad}::ypos={} sink_{pad}::zorder={pad}",
                l.x, l.y
            )
        })
        .collect();
    format!("compositor name=mix {}", pads.join(" "))
}

pub struct Channel {
    pub name: &'static str,
    pub volume: f32,
}

pub fn audio_mixer(channels: &[Channel], rtmp_url: &str, mp4_path: &str) -> String {
    let mut inputs = String::from("audiomixer name=amix ");
    for ch in channels {
        inputs.push_str(&format!(
            "appsrc name={} ! audioconvert ! audioresample ! volume volume={} ! amix. ",
            ch.name, ch.volume
        ));
    }
    format!(
        "{inputs}amix. ! avenc_aac ! aacparse ! tee name=t \
         t. ! queue ! rtmp2sink location={rtmp_url} \
         t. ! queue ! mp4mux ! filesink location={mp4_path}"
    )
}

pub fn live_rtmp(canvas: Canvas, rtmp_url: &str) -> String {
    let (w, h) = canvas.dimensions();
    format!(
        "appsrc name=camera ! queue ! videoconvert ! video/x-raw,width={w},height={h} ! \
         compositor name=mix ! videoconvert ! androidmedia amcvidenc ! h264parse ! \
         flvmux streamable=true ! rtmp2sink location={rtmp_url}"
    )
}
