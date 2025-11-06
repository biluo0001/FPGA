# Additional clean files
cmake_minimum_required(VERSION 3.16)

if("${CONFIG}" STREQUAL "" OR "${CONFIG}" STREQUAL "Debug")
  file(REMOVE_RECURSE
  "CMakeFiles\\QtWaveDemoNew_autogen.dir\\AutogenUsed.txt"
  "CMakeFiles\\QtWaveDemoNew_autogen.dir\\ParseCache.txt"
  "QtWaveDemoNew_autogen"
  )
endif()
