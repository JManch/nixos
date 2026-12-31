import QtQuick
import qs.components

// One group at a time
Page {
    Column {
        id: column

        spacing: 12

        Tabs {
            width: parent.width
        }

        Loader {
            width: parent.width
            sourceComponent: [lights, climate, blinds][HomeAssistant.tab]
        }

        Component {
            id: lights

            Column {
                spacing: 12

                LightSliders {
                    width: parent.width
                }

                LightButtons {
                    width: parent.width
                }

                LightToggles {
                    width: parent.width
                }
            }
        }

        Component {
            id: climate

            Column {
                spacing: 12

                ClimateRow {
                    width: parent.width
                    entity: HomeAssistant.underfloorHeating
                    icon: "󱪯"
                    name: "Underfloor heating"
                }

                ClimateRow {
                    width: parent.width
                    entity: HomeAssistant.airConditioning
                    icon: "󰀛"
                    name: "Air conditioning"
                }

                ModeButtons {
                    width: parent.width
                }
            }
        }

        Component {
            id: blinds

            Column {
                spacing: 12

                BlindsSlider {
                    width: parent.width
                }

                AutoBlinds {
                    width: parent.width
                }
            }
        }
    }
}
