//
//  ContentView.swift
//  Task2
//
//  Created by Rahul on 11/11/25.
//

import SwiftUI


struct ContentView: View {
    @State private var isShowingCamera = false
    @State private var showLogSheet = false


    var body: some View {
        VStack {
            
            Button(action: {
                isShowingCamera = true
            }) {
                Text("Open Camera")
                    .font(.title2)
                    .padding()
                    .background(Color.blue)
                    .foregroundColor(.white)
                    .cornerRadius(10)
            }
            
            Button("Show Logs") {
                showLogSheet = true
            }
            .font(.title2)
            .padding()
            .background(Color.blue)
            .foregroundColor(.white)
            .cornerRadius(12)
        
        }
        .sheet(isPresented: $isShowingCamera) {
            CameraStreamView()
        }
        .sheet(isPresented: $showLogSheet) {
            DetectionLogView(detections: YOLOManager.shared.detections)
        }
    }
}

#Preview {
    ContentView()
}



struct DetectionLogView: View {
    let detections: [Detection]

    var body: some View {
           NavigationView {
               List(detections) { detection in
                   HStack {
                       Text(detection.label)
                           .font(.headline)
                       Spacer()
                       Text(String(format: "%.2f", detection.confidence))
                           .foregroundColor(.secondary)
                   }
                   .padding(.vertical, 4)
               }
               .navigationTitle("Detections")
               .navigationBarTitleDisplayMode(.inline)
           }
       }
}
