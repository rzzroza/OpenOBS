use openobs_core::{compositor_layers, Layer};

#[test]
fn compositor_sorts_pads_by_z_order_and_sets_position() {
    let layers = [Layer { z: 2, x: 100, y: 200 }, Layer { z: 1, x: 0, y: 0 }];
    let desc = compositor_layers(&layers);

    assert!(desc.contains("compositor name=mix"), "compositor: {desc}");
    let low = desc.find("sink_0::xpos=0").expect("lowest z on sink_0");
    let high = desc.find("sink_1::xpos=100").expect("highest z on sink_1");
    assert!(low < high, "z-order decides pad index: {desc}");
    assert!(desc.contains("sink_1::ypos=200"), "position per pad: {desc}");
}
