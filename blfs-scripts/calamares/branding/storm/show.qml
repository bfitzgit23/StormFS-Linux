/* StormFS slideshow for Calamares (slideshowAPI 2).
 *
 * Structure follows the stock Calamares 3.3 default slideshow: import
 * calamares.slideshow, one Presentation with N Slide children, a Timer that
 * advances while the installer runs.  Colours are the StormFS palette.
 */
import QtQuick 2.0;
import calamares.slideshow 1.0;

Presentation
{
    id: presentation

    function nextSlide() {
        presentation.goToNextSlide();
    }

    Timer {
        id: advanceTimer
        interval: 12000
        running: presentation.activatedInCalamares
        repeat: true
        onTriggered: nextSlide()
    }

    Slide {
        Rectangle {
            anchors.fill: parent
            color: "#0a192f"
        }
        Column {
            anchors.centerIn: parent
            spacing: 18
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "StormFS"
                color: "#64ffda"
                font.pixelSize: 52
                font.bold: true
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "Linux From Scratch, built with pacman and SysVinit"
                color: "#e6f1ff"
                font.pixelSize: 20
            }
        }
    }

    Slide {
        Rectangle {
            anchors.fill: parent
            color: "#0a192f"
        }
        Column {
            anchors.centerIn: parent
            spacing: 14
            Text { text: "Installing your system"; color: "#64ffda"; font.pixelSize: 34; anchors.horizontalCenter: parent.horizontalCenter }
            Text { text: "Files are copied from the live image to the disk you chose."; color: "#e6f1ff"; font.pixelSize: 18 }
            Text { text: "This takes a few minutes on a hard disk, less on an SSD."; color: "#e6f1ff"; font.pixelSize: 18 }
        }
    }

    Slide {
        Rectangle {
            anchors.fill: parent
            color: "#0a192f"
        }
        Column {
            anchors.centerIn: parent
            spacing: 14
            Text { text: "Packages with pacman"; color: "#64ffda"; font.pixelSize: 34; anchors.horizontalCenter: parent.horizontalCenter }
            Text { text: "Every program on this system came from source on the build machine."; color: "#e6f1ff"; font.pixelSize: 18 }
            Text { text: "pacman records what is installed, so updates and removals stay clean."; color: "#e6f1ff"; font.pixelSize: 18 }
        }
    }

    Slide {
        Rectangle {
            anchors.fill: parent
            color: "#0a192f"
        }
        Column {
            anchors.centerIn: parent
            spacing: 14
            Text { text: "XFCE, LightDM, GRUB"; color: "#64ffda"; font.pixelSize: 34; anchors.horizontalCenter: parent.horizontalCenter }
            Text { text: "The desktop starts at the login screen."; color: "#e6f1ff"; font.pixelSize: 18 }
            Text { text: "The boot menu works on UEFI and on legacy BIOS machines."; color: "#e6f1ff"; font.pixelSize: 18 }
        }
    }

    Slide {
        Rectangle {
            anchors.fill: parent
            color: "#0a192f"
        }
        Column {
            anchors.centerIn: parent
            spacing: 14
            Text { text: "Almost done"; color: "#64ffda"; font.pixelSize: 34; anchors.horizontalCenter: parent.horizontalCenter }
            Text { text: "Remove the installation medium, then restart."; color: "#e6f1ff"; font.pixelSize: 18 }
            Text { text: "Services are managed by SysVinit: service <name> status"; color: "#e6f1ff"; font.pixelSize: 18 }
        }
    }

    function onActivate() {
        presentation.currentSlide = 0;
    }

    function onLeave() {
    }
}
