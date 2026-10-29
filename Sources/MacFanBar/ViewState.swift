import SwiftUI

// Select the property-wrapper type explicitly. Newer SDKs also export a State
// macro whose plugin is absent from Command Line Tools installations.
typealias ViewState<Value> = SwiftUI.State<Value>
