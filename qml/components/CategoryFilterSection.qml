import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

// Category picker: one column per group, items stacked underneath.
Item {
    id: root

    property var searchManager: null
    property var libraryModel: null
    property bool collapsible: false
    property bool isExpanded: true
    signal selectionChanged()

    // Dhaka Flix (Server 1) groups
    readonly property var dhakaFlixGroups: [
        {
            title: "English Movies",
            items: [
                { id: "english_movies", name: "English Movies" },
                { id: "english_movies_1080p", name: "English Movies 1080p" },
                { id: "awards_tv_shows", name: "Awards & TV Shows" }
            ]
        },
        {
            title: "Hindi Movies",
            items: [
                { id: "hindi_movies", name: "Hindi Movies" },
                { id: "south_movies_hindi_dubbed", name: "South-Movie Hindi Dubbed" }
            ]
        },
        {
            title: "Animation",
            items: [
                { id: "animation_movies", name: "Animation Movies" },
                { id: "animation_movies_1080p", name: "Animation Movies 1080p" }
            ]
        },
        {
            title: "Other Movies",
            items: [
                { id: "foreign_movies", name: "Foreign Movies" },
                { id: "documentary", name: "Documentary" },
                { id: "movies_3d", name: "3D Movies" }
            ]
        },
        {
            title: "Regional Movies",
            items: [
                { id: "south_movies", name: "South Indian Movies" },
                { id: "kolkata_bangla_movies", name: "Kolkata Bangla Movies" },
                { id: "satyajit_ray_films", name: "Satyajit Ray Films" }
            ]
        },
        {
            title: "TV & Web Series",
            items: [
                { id: "tv_web_series", name: "TV & Web Series" },
                { id: "korean_series", name: "Korean TV & Web Series" },
                { id: "cartoon_tv_series", name: "Cartoon TV Series" },
                { id: "wwe_aew", name: "WWE & AEW Wrestling" }
            ]
        }
    ]

    // Circle FTP (Server 3) groups
    readonly property var circleFtpGroups: [
        {
            title: "English Movies",
            items: [
                { id: "circle_eng_movies", name: "English Movies" },
                { id: "circle_featured", name: "Featured Posts" }
            ]
        },
        {
            title: "Hindi Movies",
            items: [
                { id: "circle_hindi_movies", name: "Hindi Movies" },
                { id: "circle_hindi_dubbed", name: "Hindi Dubbed Movies" },
                { id: "circle_south_dubbed", name: "South Dubbed Movies" }
            ]
        },
        {
            title: "Animation",
            items: [
                { id: "circle_anim_movies", name: "Animation Movies" },
                { id: "circle_anim_dubbed", name: "Animation Dubbed" },
                { id: "circle_anime_series", name: "Anime Series" }
            ]
        },
        {
            title: "Other Movies",
            items: [
                { id: "circle_foreign_movies", name: "Foreign Movies" },
                { id: "circle_south_movies", name: "South Indian Movies" },
                { id: "circle_doc", name: "Documentary" }
            ]
        },
        {
            title: "TV & Shows",
            items: [
                { id: "circle_tv_eng", name: "English & Foreign TV Series" },
                { id: "circle_tv_dubbed", name: "Dubbed TV Series" },
                { id: "circle_tv_hindi", name: "Hindi TV Serials" },
                { id: "circle_indian_shows", name: "Indian TV Shows" }
            ]
        },
        {
            title: "Others",
            items: [
                { id: "circle_wwe", name: "WWE" },
                { id: "circle_awards", name: "Awards Shows" },
                { id: "circle_software", name: "Software" },
                { id: "circle_pc_games", name: "PC & Console Games" }
            ]
        }
    ]

    // ICC FTP (Server 2) groups
    readonly property var iccftpGroups: [
        {
            title: "English Movies",
            items: [
                { id: "icc_eng_movies", name: "English Movies" },
                { id: "icc_excl_1080p", name: "Exclusive Full-HD" },
                { id: "icc_4k", name: "4K Movies" },
                { id: "icc_3d", name: "3D Movies" }
            ]
        },
        {
            title: "Hindi Movies",
            items: [
                { id: "icc_hindi", name: "Hindi Movies" },
                { id: "icc_south_dubbed", name: "South Hindi Dubbed" },
                { id: "icc_dual_audio", name: "Dual Audio" }
            ]
        },
        {
            title: "Animation",
            items: [
                { id: "icc_animated", name: "Animation Movies" },
                { id: "icc_cartoon_tv", name: "Cartoon TV Series" },
                { id: "icc_anime", name: "Anime TV Series" }
            ]
        },
        {
            title: "Other Movies",
            items: [
                { id: "icc_tamil", name: "Tamil & Telugu" },
                { id: "icc_foreign", name: "Foreign Movies" },
                { id: "icc_doc", name: "Documentary" }
            ]
        },
        {
            title: "Regional Movies",
            items: [
                { id: "icc_kolkata", name: "Kolkata Bangla" },
                { id: "icc_bangladesh", name: "Bangladesh Bangla" },
                { id: "icc_malayalam", name: "Malayalam Movies" }
            ]
        },
        {
            title: "TV & Web Series",
            items: [
                { id: "icc_tv_eng", name: "English TV Series" },
                { id: "icc_tv_hindi", name: "Hindi TV Series" },
                { id: "icc_korean", name: "Korean TV Series" },
                { id: "icc_wwe", name: "WWE & AEW" }
            ]
        }
    ]

    readonly property var categoryGroups: (fluxUser && fluxUser.activeServer === 1) ? dhakaFlixGroups
                                        : ((fluxUser && fluxUser.activeServer === 3) ? circleFtpGroups : iccftpGroups)

    readonly property bool groupsOpen: !root.collapsible || root.isExpanded
    property real maxFilterHeight: 440

    implicitHeight: mainColumn.implicitHeight

    Column {
        id: mainColumn
        width: parent.width
        spacing: 0

        RowLayout {
            width: parent.width
            height: visible ? 40 : 0
            visible: root.collapsible

            Row {
                spacing: 8

                Text {
                    text: "Categories"
                    font.pixelSize: 16
                    font.weight: Font.DemiBold
                    color: toggleHover.hovered ? Theme.accentHover : Theme.text
                }

                FluxIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: root.groupsOpen ? "chevronUp" : "chevronDown"
                    color: Theme.textDim
                    size: 16
                }

                HoverHandler {
                    id: toggleHover
                    cursorShape: Qt.PointingHandCursor
                }
                TapHandler { onTapped: root.isExpanded = !root.isExpanded }
            }

            Text {
                Layout.fillWidth: true
                text: !root.searchManager || root.searchManager.isAllSelected
                      ? "All selected" : root.searchManager.selectedCount + " selected"
                color: Theme.textMute
                font.pixelSize: 12
            }

            FluxButton {
                visible: root.groupsOpen
                text: root.searchManager && root.searchManager.isAllSelected ? "Clear all" : "Select all"
                variant: "ghost"
                leftPadding: 10
                rightPadding: 10
                implicitHeight: 32
                onClicked: {
                    if (!root.searchManager) return
                    root.searchManager.toggleAll()
                    root.selectionChanged()
                }
            }
        }

        Flickable {
            id: filters
            width: parent.width
            height: root.groupsOpen ? Math.min(root.maxFilterHeight, contentHeight) : 0
            clip: true
            interactive: contentHeight > height
            contentWidth: width
            contentHeight: groups.implicitHeight + 12
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: FluxScrollBar {}
            Behavior on height { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

            GridLayout {
                id: groups
                y: 8
                width: filters.width - (filters.contentHeight > root.maxFilterHeight ? 14 : 0)
                columns: width >= 780 ? 3 : (width >= 510 ? 2 : 1)
                columnSpacing: 12
                rowSpacing: 12

                Repeater {
                    model: root.categoryGroups

                    delegate: Rectangle {
                        id: group
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        Layout.fillHeight: true
                        implicitHeight: entries.implicitHeight + 20
                        color: Theme.searchSurface

                        Column {
                            id: entries
                            x: 8
                            y: 10
                            width: parent.width - 16

                            Text {
                                leftPadding: 10
                                height: 32
                                text: group.modelData.title
                                color: Theme.text
                                font.pixelSize: 14
                                font.weight: Font.DemiBold
                                verticalAlignment: Text.AlignVCenter
                            }

                            Repeater {
                                model: group.modelData.items
                                delegate: Rectangle {
                                    id: option
                                    required property var modelData
                                    readonly property bool selected: !root.searchManager ||
                                        root.searchManager.selectedCategoryIds.indexOf(modelData.id) !== -1
                                    width: entries.width
                                    height: 32
                                    color: hover.hovered ? Theme.surfaceHi : "transparent"
                                    Behavior on color { ColorAnimation { duration: 100 } }

                                    Text {
                                        anchors.fill: parent
                                        leftPadding: 10
                                        rightPadding: 34
                                        verticalAlignment: Text.AlignVCenter
                                        text: option.modelData.name
                                        elide: Text.ElideRight
                                        font.pixelSize: 13
                                        color: hover.hovered ? Theme.text : (option.selected ? Theme.textDim : Theme.textMute)
                                    }

                                    FluxIcon {
                                        anchors.right: parent.right
                                        anchors.rightMargin: 10
                                        anchors.verticalCenter: parent.verticalCenter
                                        name: "check"
                                        size: 15
                                        color: Theme.accent
                                        opacity: option.selected ? 1 : (hover.hovered ? 0.35 : 0)
                                        Behavior on opacity { NumberAnimation { duration: 120 } }
                                    }

                                    HoverHandler {
                                        id: hover
                                        cursorShape: Qt.PointingHandCursor
                                    }
                                    TapHandler {
                                        onTapped: {
                                            if (!root.searchManager) return
                                            root.searchManager.toggleCategory(option.modelData.id)
                                            root.selectionChanged()
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
