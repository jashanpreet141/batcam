import SwiftUI
import UIKit

struct RootView: View {
    @StateObject private var controller = CameraController()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            content
        }
        .onAppear {
            controller.start()
        }
        .onChange(of: scenePhase) { newPhase in
            controller.handleScenePhase(newPhase)
        }
    }

    @ViewBuilder
    private var content: some View {
        if controller.permissionDenied {
            PermissionView()
        } else if let error = controller.errorMessage, !controller.isSessionRunning {
            SetupErrorView(message: error) {
                controller.retrySetup()
            }
        } else if controller.isStarting || !controller.isSessionRunning {
            LaunchView()
        } else {
            CameraScreen(controller: controller)
        }
    }
}

struct LaunchView: View {
    var body: some View {
        VStack(spacing: 14) {
            Text("batcam")
                .font(.system(size: 34, weight: .heavy, design: .rounded))
                .foregroundStyle(BatTheme.accent)
            Text("MANUAL CAMERA · iPHONE X")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .tracking(2.0)
                .foregroundStyle(BatTheme.muted)
            ProgressView()
                .tint(BatTheme.accent)
                .padding(.top, 6)
            Text("Starting the camera…")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(BatTheme.muted)
        }
        .padding(30)
    }
}

struct PermissionView: View {
    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "camera.aperture")
                .font(.system(size: 36, weight: .semibold))
                .foregroundStyle(BatTheme.accent)
            Text("Camera access is off")
                .font(.system(size: 21, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            Text("batcam needs the camera to shoot manual photos and video. Enable Camera for batcam in Settings, then come back—it will start automatically.")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(BatTheme.muted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 430)
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            } label: {
                Label("OPEN SETTINGS", systemImage: "gearshape")
            }
            .buttonStyle(BatCapsuleButtonStyle(prominent: true))
            .padding(.top, 4)
        }
        .padding(24)
    }
}

struct SetupErrorView: View {
    let message: String
    let onRetry: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 32, weight: .semibold))
                .foregroundStyle(BatTheme.warn)
            Text("Camera unavailable")
                .font(.system(size: 21, weight: .bold, design: .rounded))
            Text(message)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(BatTheme.muted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 460)
            Button {
                onRetry()
            } label: {
                Label("TRY AGAIN", systemImage: "arrow.clockwise")
            }
            .buttonStyle(BatCapsuleButtonStyle(prominent: true))
        }
        .padding(24)
    }
}
