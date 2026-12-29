#
# To learn more about a Podspec see http://guides.cocoapods.org/syntax/podspec.html.
# Run `pod lib lint rust_lib_atelier_roman.podspec` to validate before publishing.
#

# Fonctions de flutter_rust_bridge que Dart cherche au démarrage : l'éditeur de liens doit
# les garder, avec tout ce dont elles dépendent. (Le « -force_load » habituel prendrait aussi
# les parties de llama.cpp inutilisées, comme le téléchargement par httplib, qui ne se lient pas.)
# Liste : « lookup » dans le paquet Dart flutter_rust_bridge ; à revoir si sa version change.
fonctions_du_pont = %w[
  frb_pde_ffi_dispatcher_primary
  frb_pde_ffi_dispatcher_sync
  frb_dart_fn_deliver_output
  frb_get_rust_content_hash
  frb_dart_opaque_dart2rust_encode
  frb_dart_opaque_drop_thread_box_persistent_handle
  frb_dart_opaque_rust2dart_decode
  frb_rust_vec_u8_new
  frb_rust_vec_u8_resize
  frb_rust_vec_u8_free
  frb_init_frb_dart_api_dl
  frb_free_wire_sync_rust2dart_dco
  frb_free_wire_sync_rust2dart_sse
  frb_create_shutdown_callback
]

Pod::Spec.new do |s|
  s.name             = 'rust_lib_atelier_roman'
  s.version          = '0.0.1'
  s.summary          = 'A new Flutter FFI plugin project.'
  s.description      = <<-DESC
A new Flutter FFI plugin project.
                       DESC
  s.homepage         = 'http://example.com'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'Your Company' => 'email@example.com' }

  # This will ensure the source files in Classes/ are included in the native
  # builds of apps using this FFI plugin. Podspec does not support relative
  # paths, so Classes contains a forwarder C file that relatively imports
  # `../src/*` so that the C sources can be shared among all target platforms.
  s.source           = { :path => '.' }
  s.source_files = 'Classes/**/*'
  s.dependency 'Flutter'
  s.platform = :ios, '15.0'

  # Demandés par llama.cpp (IA locale) : Xcode ne les déduit pas de la bibliothèque Rust.
  s.frameworks = 'Accelerate', 'Foundation', 'Metal', 'MetalKit'
  s.libraries = 'c++'

  # Flutter.framework does not contain a i386 slice.
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
  s.swift_version = '5.0'

  s.script_phase = {
    :name => 'Build Rust library',
    # First argument is relative path to the `rust` folder, second is name of rust library
    # bindgen (moteur de grammaire) : en-têtes C du SDK iOS.
    :script => 'export BINDGEN_EXTRA_CLANG_ARGS="-isysroot $SDKROOT"; sh "$PODS_TARGET_SRCROOT/../cargokit/build_pod.sh" ../../rust rust_lib_atelier_roman',
    :execution_position => :before_compile,
    :input_files => ['${BUILT_PRODUCTS_DIR}/cargokit_phony'],
    # Let XCode know that the static library referenced in OTHER_LDFLAGS below is
    # created by this build step.
    :output_files => ["${BUILT_PRODUCTS_DIR}/librust_lib_atelier_roman.a"],
  }
  s.pod_target_xcconfig = {
    'DEFINES_MODULE' => 'YES',
    # Flutter.framework does not contain a i386 slice.
    'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386',
    'OTHER_LDFLAGS' => '${BUILT_PRODUCTS_DIR}/librust_lib_atelier_roman.a ' + fonctions_du_pont.map { |f| "-Wl,-u,_#{f}" }.join(' '),
  }
end