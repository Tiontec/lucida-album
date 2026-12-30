import Foundation
import CryptoKit

struct PlanRuntime {
    static let library = PlanLibrary(
        directory:FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("CameraPlans"),
        catalog:PersonalPlan.Catalog(styles:stylePresets.map { $0.sid },filters:FilterStore.items.map { $0.sid },
            tools:PanelRegistry.items.map { $0.id },films:Cinema.stock))
}
