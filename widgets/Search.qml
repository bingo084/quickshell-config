import Quickshell
import qs.components
import qs.services

BarButton {
    required property ShellScreen screen
    onClicked: LauncherService.toggle(screen)

    content: Icon {
        name: "system-search-symbolic"
    }
}
