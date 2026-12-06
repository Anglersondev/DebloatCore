import CoreFoundation
import Foundation

/// Valor de preferência tipado. `absent` existe para preservar a diferença entre
/// "chave inexistente", "falso" e "valor personalizado" (seção 29).
public enum PreferenceValue: Codable, Equatable, Hashable, Sendable, CustomStringConvertible {
    case absent
    case bool(Bool)
    case int(Int)
    case double(Double)
    case string(String)

    public var description: String {
        switch self {
        case .absent: return "(inexistente)"
        case .bool(let v): return v ? "true" : "false"
        case .int(let v): return String(v)
        case .double(let v): return String(v)
        case .string(let v): return "\"\(v)\""
        }
    }

    /// Objeto compatível com PropertyListSerialization; `nil` para `absent`.
    public var plistObject: Any? {
        switch self {
        case .absent: return nil
        case .bool(let v): return v
        case .int(let v): return v
        case .double(let v): return v
        case .string(let v): return v
        }
    }

    /// Converte um objeto lido de um plist. Tipos não suportados viram `nil`
    /// para que o chamador recuse a operação em vez de adivinhar.
    public init?(plistObject: Any?) {
        guard let object = plistObject else { self = .absent; return }
        if let n = object as? NSNumber {
            // CFBoolean é um NSNumber; diferencie pelo tipo CF.
            if CFGetTypeID(n) == CFBooleanGetTypeID() {
                self = .bool(n.boolValue)
            } else if ["f", "d"].contains(String(cString: n.objCType)) {
                self = .double(n.doubleValue)
            } else {
                guard Int(n.stringValue) != nil else { return nil }
                self = .int(n.intValue)
            }
            return
        }
        if let s = object as? String { self = .string(s); return }
        return nil
    }

    private enum CodingKeys: String, CodingKey { case type, value }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        switch try c.decode(String.self, forKey: .type) {
        case "absent": self = .absent
        case "bool": self = .bool(try c.decode(Bool.self, forKey: .value))
        case "int": self = .int(try c.decode(Int.self, forKey: .value))
        case "double": self = .double(try c.decode(Double.self, forKey: .value))
        case "string": self = .string(try c.decode(String.self, forKey: .value))
        case let other:
            throw DecodingError.dataCorruptedError(forKey: .type, in: c, debugDescription: "tipo desconhecido: \(other)")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .absent: try c.encode("absent", forKey: .type)
        case .bool(let v): try c.encode("bool", forKey: .type); try c.encode(v, forKey: .value)
        case .int(let v): try c.encode("int", forKey: .type); try c.encode(v, forKey: .value)
        case .double(let v): try c.encode("double", forKey: .type); try c.encode(v, forKey: .value)
        case .string(let v): try c.encode("string", forKey: .type); try c.encode(v, forKey: .value)
        }
    }
}
