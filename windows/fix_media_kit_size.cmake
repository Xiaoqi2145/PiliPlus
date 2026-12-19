# The pinned media_kit_video plugin divides integers before scaling and
# clamps the axes independently. Patch only the build copy, never the pub cache.
get_target_property(plugin_dir media_kit_video_plugin SOURCE_DIR)
get_target_property(plugin_sources media_kit_video_plugin SOURCES)
if("video_output.cc" IN_LIST plugin_sources)
  set(source "${plugin_dir}/video_output.cc")
  set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${source}")
  file(READ "${source}" output_code)
  foreach(axis width height)
    if(axis STREQUAL "width")
      set(other height)
    else()
      set(other width)
    endif()
    string(TOUPPER "${axis}" a)
    string(TOUPPER "${other}" b)
    set(old "if (${axis} >= SW_RENDERING_MAX_${a}) {
      return SW_RENDERING_MAX_${a};
    }
    if (${other} >= SW_RENDERING_MAX_${b}) {
      return ${axis} / ${other} * SW_RENDERING_MAX_${b};
    }")
    string(FIND "${output_code}" "${old}" pos)
    if(pos EQUAL -1)
      message(FATAL_ERROR "Review media_kit_video software sizing after plugin update")
    endif()
    string(REPLACE "${old}" "return FitSoftwareFrame(width, height).${axis};"
      output_code "${output_code}")
  endforeach()
  set(patched "${CMAKE_CURRENT_BINARY_DIR}/video_output.cc")
  file(WRITE "${patched}.in" "#include \"software_frame.h\"\n${output_code}")
  configure_file("${patched}.in" "${patched}" COPYONLY)
  list(REMOVE_ITEM plugin_sources "video_output.cc")
  set_property(TARGET media_kit_video_plugin PROPERTY SOURCES ${plugin_sources} "${patched}")
  target_include_directories(media_kit_video_plugin PRIVATE "${plugin_dir}" "${CMAKE_CURRENT_SOURCE_DIR}")
endif()
