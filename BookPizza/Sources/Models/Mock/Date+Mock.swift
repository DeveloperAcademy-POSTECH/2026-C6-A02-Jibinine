//
//  Date+Mock.swift
//  BookPizza
//
//  Created by kosoobin on 10/2/26.
//

import Foundation

nonisolated extension Date {
    /// 목업용 날짜 생성 (예: Date.mock(2026, 1, 3))
    static func mock(_ year: Int, _ month: Int, _ day: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: year, month: month, day: day)) ?? .now
    }
}
