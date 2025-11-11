//
//  Task2App.swift
//  Task2
//
//  Created by Rahul on 11/11/25.
//

import SwiftUI
import Combine

@main
struct Task2App: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}


struct GlobalToastView: View {
    @ObservedObject var toast = ToastManager.shared
    
    var body: some View {
        if let message = toast.message {
            VStack {
                Spacer()
                Text(message)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .background(Color.black.opacity(0.8))
                    .foregroundColor(.white)
                    .cornerRadius(12)
                    .shadow(radius: 5)
                    .padding(.bottom, 50)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            .animation(.easeInOut(duration: 0.3), value: toast.message)
        }
    }
}


final class ToastManager: ObservableObject {
    static let shared = ToastManager()   // global singleton
    
    @Published var message: String? = nil
    
    private init() {}
    
    func show(_ message: String, duration: TimeInterval = 2.0) {
        DispatchQueue.main.async {
            self.message = message
            // Auto-hide after duration
            DispatchQueue.main.asyncAfter(deadline: .now() + duration) {
                withAnimation {
                    self.message = nil
                }
            }
        }
    }
}
