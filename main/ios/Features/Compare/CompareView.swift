import SwiftUI

struct CompareView: View {
    @ObservedObject var session: AppSession

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                AppSurface {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionEyebrow(text: "Compare")
                        Text("\(session.profile.currentMajor) versus \(session.profile.alternateMajor)")
                            .font(.system(size: 30, weight: .semibold, design: .serif))
                        Text("Directional comparisons should guide the decision without pretending to know the future exactly.")
                            .foregroundStyle(.secondary)
                    }
                }

                ForEach(session.comparison) { metric in
                    AppSurface {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(metric.title)
                                .font(.headline)

                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(session.profile.currentMajor)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                    Text(metric.currentValue)
                                        .font(.title3.weight(.semibold))
                                }

                                Spacer()

                                VStack(alignment: .leading, spacing: 4) {
                                    Text(session.profile.alternateMajor)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                    Text(metric.alternateValue)
                                        .font(.title3.weight(.semibold))
                                        .foregroundStyle(AppPalette.navy)
                                }
                            }

                            Text(metric.note)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .padding(20)
        }
        .navigationTitle("Compare")
        .screenBackground()
    }
}
