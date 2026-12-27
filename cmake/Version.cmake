# Also usable without Qt or a compiler via cmake -P cmake/Version.cmake.
set(_root "${CMAKE_CURRENT_LIST_DIR}/..")
file(READ "${_root}/VERSION.txt" FLUX_RELEASE)
string(STRIP "${FLUX_RELEASE}" FLUX_RELEASE)
if(NOT FLUX_RELEASE MATCHES "^([1-9][0-9]*)[.](0|[1-9][0-9]*)[.](0|[1-9][0-9]*)$")
    message(FATAL_ERROR "VERSION.txt must contain a desktop release in major.minor.patch format")
endif()
foreach(part IN ITEMS "${CMAKE_MATCH_1}" "${CMAKE_MATCH_2}" "${CMAKE_MATCH_3}")
    if(part GREATER 65535)
        message(FATAL_ERROR "Windows version components must fit in 16 bits")
    endif()
endforeach()

# Beta builds read the version without updating published links.
if("$ENV{FLUX_BETA_BUILD}" STREQUAL "1")
    return()
endif()

# GitHub Markdown and the standalone web directory need literal values.
function(refresh_release file_path pattern replacement)
    file(READ "${file_path}" before)
    if(NOT before MATCHES "${pattern}")
        message(FATAL_ERROR "Missing release reference in ${file_path}")
    endif()
    string(REGEX REPLACE "${pattern}" "${replacement}" after "${before}")
    if(NOT after STREQUAL before)
        file(WRITE "${file_path}" "${after}")
    endif()
endfunction()

set(_semver "[0-9]+[.][0-9]+[.][0-9]+")
refresh_release("${_root}/README.md"
    "(FLUX version |shields[.]io/badge/version-)${_semver}" "\\1${FLUX_RELEASE}")
foreach(page IN ITEMS README.md resources/download-button.svg web/index.html)
    refresh_release("${_root}/${page}"
        "/FLUX/releases/download/v${_semver}/FLUX-${_semver}-"
        "/FLUX/releases/download/v${FLUX_RELEASE}/FLUX-${FLUX_RELEASE}-")
endforeach()

# The published 2.3.0 release predates AppImage packaging.
set(_linux_url "https://github.com/shifatsrm09/FLUX/releases")
if(FLUX_RELEASE VERSION_GREATER "2.3.0")
    string(APPEND _linux_url "/download/v${FLUX_RELEASE}/FLUX-${FLUX_RELEASE}-x86_64.AppImage")
else()
    string(APPEND _linux_url "/tag/v${FLUX_RELEASE}")
endif()
refresh_release("${_root}/web/index.html"
    "id=\"linux-download\" href=\"[^\"]*\"" "id=\"linux-download\" href=\"${_linux_url}\"")
