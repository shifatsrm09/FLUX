cmake_minimum_required(VERSION 3.20)

include(cmake/Version.cmake)
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/VERSION.txt")
project(FLUX VERSION ${FLUX_RELEASE} LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)
set(CMAKE_AUTOUIC ON)

# Find Qt 6 modules
find_package(Qt6 6.5 REQUIRED COMPONENTS
    Core
    Gui
    Qml
    Quick
    QuickControls2
    Network
)

# libVLC configuration
if(WIN32)
    set(VLC_DIR "${CMAKE_CURRENT_SOURCE_DIR}/third_party/vlc")
    set(VLC_INCLUDE_DIRS
        "${VLC_DIR}/include"
    )
    set(VLC_LIBRARIES
        "${VLC_DIR}/lib/libvlc.lib"
        "${VLC_DIR}/lib/libvlccore.lib"
    )
else()
    find_package(PkgConfig REQUIRED)
    pkg_check_modules(LIBVLC REQUIRED libvlc)
    # Ubuntu's libvlc-dev can provide only the versioned core runtime.
    find_library(VLCCORE_LIBRARY NAMES vlccore libvlccore.so.9 REQUIRED)
    set(VLC_INCLUDE_DIRS ${LIBVLC_INCLUDE_DIRS})
    set(VLC_LIBRARIES ${LIBVLC_LIBRARIES} ${VLCCORE_LIBRARY})
endif()

include_directories(
    src
    ${VLC_INCLUDE_DIRS}
)

# Project executable (Windows GUI subsystem)
qt_add_executable(FLUX WIN32
    src/main.cpp
    src/app/Application.h
    src/app/Application.cpp
    src/app/SystemManager.h
    src/app/SystemManager.cpp
    src/app/WindowsSnapHelper.h
    src/app/WindowsSnapHelper.cpp
    src/media/VLCInstance.h
    src/media/VLCInstance.cpp
    src/media/VLCPlayer.h
    src/media/VLCPlayer.cpp
    src/media/VLCVideoItem.h
    src/media/VLCVideoItem.cpp
    src/models/TestMedia.h
    src/models/TestMedia.cpp
    src/search/SearchResult.h
    src/search/SearchResult.cpp
    src/search/SearchQuery.h
    src/search/SearchQuery.cpp
    src/search/MediaLibrary.h
    src/search/MediaLibrary.cpp
    src/search/SearchManager.h
    src/search/SearchManager.cpp
    src/search/FolderBrowser.h
    src/search/FolderBrowser.cpp
    src/downloads/DownloadManager.h
    src/downloads/DownloadManager.cpp
    src/downloads/MediaCache.h
    src/downloads/MediaCache.cpp
    src/teleparty/SyncplayClient.h
    src/teleparty/SyncplayClient.cpp
    src/teleparty/TelepartyEngine.h
    src/teleparty/TelepartyEngine.cpp
    src/teleparty/TelepartySession.h
    src/teleparty/TelepartySession.cpp
    src/teleparty/TelepartySync.h
    src/teleparty/TelepartySync.cpp
    src/core/Logger.h
    src/core/Logger.cpp
    src/core/UserStore.h
    src/core/UserStore.cpp
    src/core/BookmarkManager.h
    src/core/BookmarkManager.cpp
    src/core/Updater.h
    src/core/Updater.cpp
    src/core/Version.h
    src/core/MediaTitle.h
)

enable_language(C)
set_property(TARGET FLUX PROPERTY C_STANDARD 11)
target_sources(FLUX PRIVATE
    src/devices/DeviceSocket.cpp src/devices/DeviceSocket.h
    src/devices/DeviceSync.cpp src/devices/DeviceSync.h
    third_party/monocypher/monocypher.c
    third_party/quirc/quirc.c third_party/quirc/identify.c
    third_party/quirc/decode.c third_party/quirc/version_db.c
    third_party/qrcodegen/qrcodegen.cpp)

if(WIN32)
    set_source_files_properties(resources/flux.rc PROPERTIES
        COMPILE_DEFINITIONS "FLUX_MAJOR=${PROJECT_VERSION_MAJOR};FLUX_MINOR=${PROJECT_VERSION_MINOR};FLUX_PATCH=${PROJECT_VERSION_PATCH}")
    target_sources(FLUX PRIVATE resources/flux.rc)
    target_link_libraries(FLUX PRIVATE winhttp crypt32)
    target_compile_definitions(FLUX PRIVATE NOMINMAX)
    set_target_properties(FLUX PROPERTIES
        WIN32_EXECUTABLE TRUE
    )
else()
    find_package(Qt6 6.5 REQUIRED COMPONENTS WebSockets)
    target_link_libraries(FLUX PRIVATE Qt6::WebSockets)
endif()

option(FLUX_STORE_BUILD "Use Microsoft Store updates instead of the standalone updater" OFF)
target_compile_definitions(FLUX PRIVATE
    $<$<BOOL:${FLUX_STORE_BUILD}>:FLUX_STORE_BUILD>
    FLUX_VERSION="${PROJECT_VERSION}"
)


qt_add_resources(FLUX release_notes PREFIX "/" BASE resources FILES resources/whats-new.txt)
# Only run.bat's local build can edit the source. Packaged builds never embed the checkout path.
file(RELATIVE_PATH _build_dir "${CMAKE_SOURCE_DIR}" "${CMAKE_BINARY_DIR}")
if(_build_dir STREQUAL "build")
    target_compile_definitions(FLUX PRIVATE FLUX_NOTES_SOURCE="${CMAKE_SOURCE_DIR}/resources/whats-new.txt")
endif()

qt_add_resources(FLUX package_catalogs
    PREFIX "/packages" BASE resources/packages
    FILES
        resources/packages/mcu.json
        resources/packages/dcu.json
        resources/packages/dcu-live.json
        resources/packages/marvel_vertical.jpg
        resources/packages/DCEU_vertical.jpg
)

# Qt Quick / QML Module
qt_add_qml_module(FLUX
    URI FLUX
    VERSION 1.0
    QML_FILES
        qml/Main.qml
        qml/SearchPage.qml
        qml/LibraryPage.qml
        qml/SettingsPage.qml
        qml/PlayerView.qml
        qml/components/MediaCard.qml
        qml/components/PlaybackControls.qml
        qml/components/SearchResultItem.qml
        qml/components/SearchResultCard.qml
        qml/components/CategorySelector.qml
        qml/components/ClassicTitleBar.qml
        qml/components/WindowResizeBorders.qml
        qml/components/CategoryCheckpoints.qml
        qml/components/CategoryFilterSection.qml
        qml/components/MediaFormatter.js
        qml/components/Theme.js
        qml/components/TopPicksData.js
        qml/components/PackageSection.qml
        qml/components/MediaSources.js
        qml/components/FluxIcon.qml
        qml/components/FluxButton.qml
        qml/components/IconButton.qml
        qml/components/FluxToolTip.qml
        qml/components/FluxScrollBar.qml
        qml/components/FluxSpinner.qml
        qml/components/GlowOrb.qml
        qml/components/Equalizer.qml
        qml/components/PosterArt.qml
        qml/components/ToggleSwitch.qml
        qml/components/Breadcrumbs.qml
        qml/components/NextEpisodeCard.qml
        qml/components/ResumeToast.qml
        qml/components/DownloadsPanel.qml
        qml/components/FolderPicker.qml
        qml/components/UpdateMenu.qml
        qml/components/WhatsNewPopup.qml
        qml/components/StartupPopup.qml
        qml/components/TelepartyMenu.qml
        qml/components/CardMenu.qml
        qml/components/EpisodesPanel.qml
        qml/components/NetworkNoticeDialog.qml
    RESOURCES
        resources/flux.png
        resources/v2.png
)

target_link_libraries(FLUX PRIVATE
    Qt6::Core
    Qt6::Gui
    Qt6::Qml
    Qt6::Quick
    Qt6::QuickControls2
    Qt6::Network
    ${VLC_LIBRARIES}
)

# Windows desktop subsystem and runtime DLL handling
if(WIN32)
    target_link_libraries(FLUX PRIVATE dwmapi user32 ole32 shell32 advapi32)
    # Automatically copy libVLC runtime DLLs and plugins to output dir for running
    set(SYSTEM_VLC_DIR "C:/Program Files/VideoLAN/VLC")
    if(EXISTS "${SYSTEM_VLC_DIR}/libvlc.dll")
        add_custom_command(TARGET FLUX POST_BUILD
            COMMAND ${CMAKE_COMMAND} -E copy_if_different
                "${SYSTEM_VLC_DIR}/libvlc.dll"
                "$<TARGET_FILE_DIR:FLUX>"
            COMMAND ${CMAKE_COMMAND} -E copy_if_different
                "${SYSTEM_VLC_DIR}/libvlccore.dll"
                "$<TARGET_FILE_DIR:FLUX>"
            COMMAND ${CMAKE_COMMAND} -E make_directory
                "$<TARGET_FILE_DIR:FLUX>/resources"
            COMMAND ${CMAKE_COMMAND} -E copy_if_different
                "${CMAKE_CURRENT_SOURCE_DIR}/resources/media_library.json"
                "$<TARGET_FILE_DIR:FLUX>/resources/media_library.json"
            COMMAND ${CMAKE_COMMAND} -E copy_if_different
                "${CMAKE_CURRENT_SOURCE_DIR}/resources/icc_library.json"
                "$<TARGET_FILE_DIR:FLUX>/resources/icc_library.json"
            COMMAND ${CMAKE_COMMAND} -E copy_if_different
                "${CMAKE_CURRENT_SOURCE_DIR}/resources/circle_library.json"
                "$<TARGET_FILE_DIR:FLUX>/resources/circle_library.json"
            COMMAND ${CMAKE_COMMAND} -E copy_if_different
                "${CMAKE_CURRENT_SOURCE_DIR}/resources/flux.ico"
                "$<TARGET_FILE_DIR:FLUX>/resources/flux.ico"
            COMMENT "Copying runtime assets and libVLC binaries to build output directory"
        )
    endif()
else()
    set_target_properties(FLUX PROPERTIES
        RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/bin"
    )
    add_custom_command(TARGET FLUX POST_BUILD
        COMMAND ${CMAKE_COMMAND} -E make_directory
            "$<TARGET_FILE_DIR:FLUX>/resources"
        COMMAND ${CMAKE_COMMAND} -E copy_if_different
            "${CMAKE_CURRENT_SOURCE_DIR}/resources/media_library.json"
            "$<TARGET_FILE_DIR:FLUX>/resources/media_library.json"
        COMMAND ${CMAKE_COMMAND} -E copy_if_different
            "${CMAKE_CURRENT_SOURCE_DIR}/resources/icc_library.json"
            "$<TARGET_FILE_DIR:FLUX>/resources/icc_library.json"
        COMMAND ${CMAKE_COMMAND} -E copy_if_different
            "${CMAKE_CURRENT_SOURCE_DIR}/resources/circle_library.json"
            "$<TARGET_FILE_DIR:FLUX>/resources/circle_library.json"
        COMMENT "Copying runtime assets to build output directory"
    )
endif()

add_executable(flux_test_media_title tests/test_media_title.cpp)
target_link_libraries(flux_test_media_title PRIVATE Qt6::Core)

# Standalone CLI test for SearchManager
add_executable(flux_test_search
    tests/test_search.cpp
    src/search/SearchResult.h
    src/search/SearchResult.cpp
    src/search/SearchQuery.h
    src/search/SearchQuery.cpp
    src/search/MediaLibrary.h
    src/search/MediaLibrary.cpp
    src/search/SearchManager.h
    src/search/SearchManager.cpp
    src/core/Logger.h
    src/core/Logger.cpp
)
target_link_libraries(flux_test_search PRIVATE
    Qt6::Core
    Qt6::Network
    Qt6::Qml
)

# Standalone CLI test for Circle FTP & suggestions
add_executable(flux_test_circle
    tests/test_circle_integration.cpp
    src/search/SearchResult.h
    src/search/SearchResult.cpp
    src/search/SearchQuery.h
    src/search/SearchQuery.cpp
    src/search/MediaLibrary.h
    src/search/MediaLibrary.cpp
    src/search/SearchManager.h
    src/search/SearchManager.cpp
    src/core/Logger.h
    src/core/Logger.cpp
)
target_link_libraries(flux_test_circle PRIVATE
    Qt6::Core
    Qt6::Network
    Qt6::Qml
)

# Standalone CLI test for category switching and stale-result prevention
add_executable(flux_test_category_switch
    tests/test_category_switch.cpp
    src/search/SearchResult.h
    src/search/SearchResult.cpp
    src/search/SearchQuery.h
    src/search/SearchQuery.cpp
    src/search/MediaLibrary.h
    src/search/MediaLibrary.cpp
    src/search/SearchManager.h
    src/search/SearchManager.cpp
    src/core/Logger.h
    src/core/Logger.cpp
)
target_link_libraries(flux_test_category_switch PRIVATE
    Qt6::Core
    Qt6::Network
    Qt6::Qml
)

# Standalone checks for the forgiving search logic (query variants, scoring, typos)
add_executable(flux_test_searchquery
    tests/test_searchquery.cpp
    src/search/SearchQuery.h
    src/search/SearchQuery.cpp
)
target_link_libraries(flux_test_searchquery PRIVATE
    Qt6::Core
)

# Standalone CLI test for libVLC playback pipeline
add_executable(flux_test_playback
    tests/test_playback.cpp
    src/media/VLCInstance.h
    src/media/VLCInstance.cpp
    src/media/VLCPlayer.h
    src/media/VLCPlayer.cpp
    src/core/Logger.h
    src/core/Logger.cpp
)
target_link_libraries(flux_test_playback PRIVATE
    Qt6::Core
    Qt6::Network
    ${VLC_LIBRARIES}
)

# Standalone CLI test for Teleparty Syncplay integration
add_executable(flux_test_teleparty
    tests/test_teleparty.cpp
    src/teleparty/SyncplayClient.h
    src/teleparty/SyncplayClient.cpp
    src/teleparty/TelepartyEngine.h
    src/teleparty/TelepartyEngine.cpp
    src/teleparty/TelepartySession.h
    src/teleparty/TelepartySession.cpp
    src/teleparty/TelepartySync.h
    src/teleparty/TelepartySync.cpp
    src/search/MediaLibrary.h
    src/search/MediaLibrary.cpp
    src/media/VLCInstance.h
    src/media/VLCInstance.cpp
    src/media/VLCPlayer.h
    src/media/VLCPlayer.cpp
    src/core/Logger.h
    src/core/Logger.cpp
    src/core/UserStore.h
    src/core/UserStore.cpp
)
target_link_libraries(flux_test_teleparty PRIVATE
    Qt6::Core
    Qt6::Gui
    Qt6::Network
    Qt6::Qml
    ${VLC_LIBRARIES}
)

# Standalone deterministic test suite for the adaptive synchronization engine
add_executable(flux_test_sync_engine
    tests/test_sync_engine.cpp
    src/teleparty/SyncplayClient.h
    src/teleparty/SyncplayClient.cpp
    src/teleparty/TelepartyEngine.h
    src/teleparty/TelepartyEngine.cpp
    src/teleparty/TelepartySession.h
    src/teleparty/TelepartySession.cpp
    src/teleparty/TelepartySync.h
    src/teleparty/TelepartySync.cpp
    src/search/MediaLibrary.h
    src/search/MediaLibrary.cpp
    src/media/VLCInstance.h
    src/media/VLCInstance.cpp
    src/media/VLCPlayer.h
    src/media/VLCPlayer.cpp
    src/core/Logger.h
    src/core/Logger.cpp
    src/core/UserStore.h
    src/core/UserStore.cpp
)
target_link_libraries(flux_test_sync_engine PRIVATE
    Qt6::Core
    Qt6::Gui
    Qt6::Network
    Qt6::Qml
    ${VLC_LIBRARIES}
)

# Standalone zero-dependency Win32/GDI+ Discord-style Setup Splash Popup
if(WIN32)
    add_executable(FluxSetupSplash WIN32
        src/installer/SetupSplash.cpp
        resources/flux.rc
    )
    target_compile_definitions(FluxSetupSplash PRIVATE FLUX_VERSION="${PROJECT_VERSION}")
    if(NOT FLUX_STORE_BUILD)
        add_dependencies(FLUX FluxSetupSplash)
    endif()
    set_target_properties(FluxSetupSplash PROPERTIES
        AUTOMOC OFF
        AUTOUIC OFF
        AUTORCC OFF
        MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>"
    )
    target_link_libraries(FluxSetupSplash PRIVATE
        user32
        gdi32
        gdiplus
        shell32
        shcore
    )
endif()



