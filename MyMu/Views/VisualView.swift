import SwiftUI
import SpriteKit

struct VisualView: View {
    @EnvironmentObject var audioManager: AudioManager

    var body: some View {
        SpriteView(scene: EDMScene(size: UIScreen.main.bounds.size), options: [.allowsTransparency])
            .ignoresSafeArea()
            .background(Color.bgPrimary)
    }
}

class EDMScene: SKScene {
    private var particles: [WaveParticle] = []
    private var time: CGFloat = 0
    private var waveNodes: [SKShapeNode] = []
    private var particleEmitter: SKEmitterNode?
    private let waveCount = 5

    override init(size: CGSize) {
        super.init(size: size)
        backgroundColor = .clear
    }

    required init?(coder aDecoder: NSCoder) { fatalError() }

    override func didMove(to view: SKView) {
        setupWaves()
        setupParticles()
    }

    private func setupWaves() {
        let colors: [UIColor] = [
            UIColor(red: 0.8, green: 0.47, blue: 0.36, alpha: 0.8),
            UIColor(red: 0.8, green: 0.47, blue: 0.36, alpha: 0.5),
            UIColor(red: 0.9, green: 0.6, blue: 0.5, alpha: 0.3),
            UIColor(red: 0.6, green: 0.3, blue: 0.2, alpha: 0.4),
            UIColor(red: 1.0, green: 0.7, blue: 0.6, alpha: 0.2)
        ]

        for i in 0..<waveCount {
            let node = SKShapeNode()
            node.strokeColor = colors[i % colors.count]
            node.lineWidth = 2.0 - CGFloat(i) * 0.2
            node.fillColor = .clear
            node.blendMode = .add
            addChild(node)
            waveNodes.append(node)
        }
    }

    private func setupParticles() {
        guard let emitter = SKEmitterNode(fileNamed: "Particles") else {
            createProceduralParticles()
            return
        }
        emitter.position = CGPoint(x: size.width / 2, y: size.height / 2)
        addChild(emitter)
        particleEmitter = emitter
    }

    private func createProceduralParticles() {
        for _ in 0..<80 {
            let node = SKShapeNode(circleOfRadius: CGFloat.random(in: 1...3))
            node.fillColor = UIColor(red: 0.8, green: 0.47, blue: 0.36, alpha: CGFloat.random(in: 0.2...0.8))
            node.strokeColor = .clear
            node.blendMode = .add
            node.position = CGPoint(x: CGFloat.random(in: 0...size.width), y: CGFloat.random(in: 0...size.height))
            addChild(node)

            let duration = Double.random(in: 3...8)
            let move = SKAction.move(to: CGPoint(x: CGFloat.random(in: 0...size.width), y: CGFloat.random(in: 0...size.height)), duration: duration)
            let fade = SKAction.sequence([
                SKAction.fadeAlpha(to: CGFloat.random(in: 0.1...0.9), duration: duration / 2),
                SKAction.fadeAlpha(to: CGFloat.random(in: 0.1...0.5), duration: duration / 2)
            ])
            node.run(SKAction.repeatForever(SKAction.group([move, fade])))
        }
    }

    override func update(_ currentTime: TimeInterval) {
        time += 0.025
        updateWaves()
    }

    private func updateWaves() {
        let centerY = size.height * 0.5
        let width = size.width
        let pointCount = 100

        for (waveIndex, waveNode) in waveNodes.enumerated() {
            let path = CGMutablePath()
            let amplitude = CGFloat(30 + waveIndex * 15) * (1.0 + sin(time * 0.3 + CGFloat(waveIndex)) * 0.3)
            let frequency = CGFloat(1 + waveIndex) * 0.5
            let phaseOffset = time * (1.0 + CGFloat(waveIndex) * 0.3)
            let yOffset = CGFloat(waveIndex - waveCount / 2) * 40

            for i in 0...pointCount {
                let x = width * CGFloat(i) / CGFloat(pointCount)
                let y = centerY + yOffset + amplitude * sin(frequency * CGFloat(i) / CGFloat(pointCount) * .pi * 2 + phaseOffset)

                if i == 0 { path.move(to: CGPoint(x: x, y: y)) }
                else { path.addLine(to: CGPoint(x: x, y: y)) }
            }

            waveNode.path = path
        }
    }
}

struct WaveParticle {
    var position: CGPoint
    var velocity: CGPoint
    var alpha: CGFloat
    var radius: CGFloat
}
