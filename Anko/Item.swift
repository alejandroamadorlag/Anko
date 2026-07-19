//
//  Item.swift
//  Anko
//
//  Created by Alejandro Amador Lagunes on 18/07/26.
//

import Foundation
import SwiftData

@Model
final class Item {
    var timestamp: Date
    
    init(timestamp: Date) {
        self.timestamp = timestamp
    }
}
