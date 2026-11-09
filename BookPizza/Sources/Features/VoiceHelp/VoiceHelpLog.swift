//
//  VoiceHelpLog.swift
//  BookPizza
//
//  Created by kosoobin on 11/9/26.
//

import Foundation

/// 음성 도움말 디버그 로그 (Debug 빌드에서만 Xcode 콘솔에 "[VoiceHelp] …"로 출력)
/// - 실기기에서 "안내가 안 나온다", "못 알아듣는다"를 확인할 때
///   어느 단계까지 갔는지, 인식기가 실제로 무엇을 들었는지 보기 위한 용도
nonisolated enum VoiceHelpLog {
    static func debug(_ message: @autoclosure () -> String) {
        #if DEBUG
        print("[VoiceHelp] \(message())")
        #endif
    }
}
