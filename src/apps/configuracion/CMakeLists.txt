cmake_minimum_required(VERSION 3.20)
project(cristal-settings VERSION 1.0.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(Qt6 6.4 REQUIRED COMPONENTS Core Gui Widgets DBus Qml Quick QuickControls2 Svg)
find_package(KF6Config REQUIRED)
find_package(KF6WindowSystem REQUIRED)
find_package(KF6CoreAddons REQUIRED)
find_package(KF6KCMUtils REQUIRED)

qt_standard_project_setup()
if(QT_KNOWN_POLICY_QTP0001)
    qt_policy(SET QTP0001 NEW)   # módulo QML bajo qrc:/qt/qml (Qt ≥ 6.5)
endif()
if(QT_KNOWN_POLICY_QTP0004)
    qt_policy(SET QTP0004 NEW)   # qmldir también en la subcarpeta qml/
endif()

qt_add_executable(cristal-settings
    src/main.cpp
    src/backend.cpp
    src/backend.h
    src/iconprovider.h
    src/modulewindow.cpp
    src/modulewindow.h
)

set_source_files_properties(qml/Theme.qml qml/Sys.qml PROPERTIES QT_QML_SINGLETON_TYPE TRUE)

# En equipos modestos las pantallas QML no se precompilan (tarda muchísimo): Qt las prepara al abrirlas
if(ISLAUI_RAPIDO)
    set(ISLAUI_QML_OPCIONES NO_CACHEGEN)
endif()

qt_add_qml_module(cristal-settings
    URI Cristal
    VERSION 1.0
    ${ISLAUI_QML_OPCIONES}
    QML_FILES
        qml/Main.qml
        qml/Theme.qml
        qml/Sys.qml
        qml/Pages.js
        qml/Sidebar.qml
        qml/GenericPage.qml
        qml/RowsCard.qml
        qml/RowDelegate.qml
        qml/Card.qml
        qml/GSwitch.qml
        qml/GSlider.qml
        qml/GCombo.qml
        qml/GSeg.qml
        qml/GButton.qml
        qml/TextRow.qml
        qml/WindowButton.qml
        qml/TrafficLights.qml
        qml/NavButton.qml
        qml/GlobalThemes.qml
        qml/Wallpapers.qml
        qml/LockBackground.qml
        qml/WifiList.qml
        qml/BluetoothList.qml
        qml/Displays.qml
        qml/Audio.qml
        qml/Battery.qml
        qml/InputDevices.qml
        qml/VirtualDesktops.qml
        qml/Activities.qml
        qml/Printers.qml
        qml/UserCard.qml
        qml/Autostart.qml
        qml/Services.qml
        qml/About.qml
        qml/Updates.qml
        qml/EffectsList.qml
        qml/AllModules.qml
        qml/IslaPage.qml
        qml/MuestraCentro.qml
        qml/IslaUpdate.qml
        qml/LiquidRim.qml
        qml/Welcome.qml
        qml/Marea.qml
        qml/BotonIsla.qml
        qml/TextoCristal.qml
        qml/Dibujo.qml
        qml/MenuIsla.qml
)

file(GLOB CRISTAL_ICONS RELATIVE ${CMAKE_CURRENT_SOURCE_DIR} icons/*.svg)
qt_add_resources(cristal-settings "cristal_icons" PREFIX "/cristal-icons" BASE icons FILES ${CRISTAL_ICONS})
qt_add_resources(cristal-settings "cristal_appicon" PREFIX "/" BASE data FILES data/islaui-configuracion.svg)

target_link_libraries(cristal-settings PRIVATE
    Qt6::Core Qt6::Gui Qt6::Widgets Qt6::DBus Qt6::Qml Qt6::Quick Qt6::QuickControls2 Qt6::Svg
    KF6::ConfigCore KF6::WindowSystem KF6::CoreAddons KF6::KCMUtils
)

include(GNUInstallDirs)
install(TARGETS cristal-settings RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(FILES data/io.github.cristal.settings.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
# Icono de la app en el tema hicolor
install(FILES data/islaui-configuracion.svg DESTINATION ${CMAKE_INSTALL_DATADIR}/icons/hicolor/scalable/apps)
