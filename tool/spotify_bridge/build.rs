fn main() {
    println!("cargo:rerun-if-changed=proto");
    protobuf_codegen::Codegen::new()
        .pure()
        .includes(["proto"])
        .inputs(["proto/raw_core_stream.proto", "proto/events.proto"])
        .cargo_out_dir("proto")
        .run_from_script();
}
