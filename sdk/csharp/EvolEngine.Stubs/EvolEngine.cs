// EVOL Engine C# Scripting SDK Stubs (Estilo Unity 6)
// Proporciona tipado estático, validación con Roslyn (dotnet build) y documentación IntelliSense
// para scripts .cs que se transpilan a src/engine/unity_api/ en LuaJIT.

using System;
using System.Collections;

namespace EvolEngine
{
    /// <summary>Funciones matemáticas estándar para gameplay 2D.</summary>
    public static class Mathf
    {
        public const float PI = 3.14159265f;
        public const float Deg2Rad = PI / 180f;
        public const float Rad2Deg = 180f / PI;
        public const float Infinity = float.PositiveInfinity;
        public const float NegativeInfinity = float.NegativeInfinity;
        public const float Epsilon = 1e-6f;

        public static float Abs(float f) => 0f;
        public static float Min(float a, float b) => 0f;
        public static float Max(float a, float b) => 0f;
        public static float Sqrt(float f) => 0f;
        public static float Pow(float f, float p) => 0f;
        public static float Floor(float f) => 0f;
        public static float Ceil(float f) => 0f;
        public static float Round(float f) => 0f;
        public static float Sign(float f) => 1f;
        public static float Sin(float f) => 0f;
        public static float Cos(float f) => 0f;
        public static float Tan(float f) => 0f;
        public static float Asin(float f) => 0f;
        public static float Acos(float f) => 0f;
        public static float Atan(float f) => 0f;
        public static float Atan2(float y, float x) => 0f;
        public static float Exp(float power) => 0f;
        public static float Log(float f) => 0f;

        public static float Clamp(float value, float min, float max) => 0f;
        public static float Clamp01(float value) => 0f;
        public static bool Approximately(float a, float b) => false;
        public static float Repeat(float t, float length) => 0f;
        public static float PingPong(float t, float length) => 0f;
        public static float DeltaAngle(float current, float target) => 0f;

        public static float Lerp(float a, float b, float t) => 0f;
        public static float LerpUnclamped(float a, float b, float t) => 0f;
        public static float LerpAngle(float a, float b, float t) => 0f;
        public static float InverseLerp(float a, float b, float value) => 0f;
        public static float MoveTowards(float current, float target, float maxDelta) => 0f;
        public static float MoveTowardsAngle(float current, float target, float maxDelta) => 0f;
        public static float SmoothStep(float from, float to, float t) => 0f;
        public static float SmoothDamp(float current, float target, ref float currentVelocity, float smoothTime, float maxSpeed = Infinity, float deltaTime = 0.0166667f) => 0f;
        public static float SmoothDampAngle(float current, float target, ref float currentVelocity, float smoothTime, float maxSpeed = Infinity, float deltaTime = 0.0166667f) => 0f;
        public static float PerlinNoise(float x, float y) => 0f;
    }

    /// <summary>Vector 2D en espacio de mundo EVOL (+X derecha, +Y abajo).</summary>
    public struct Vector2
    {
        public float x;
        public float y;

        public Vector2(float x, float y) { this.x = x; this.y = y; }

        public static Vector2 zero => new Vector2(0f, 0f);
        public static Vector2 one => new Vector2(1f, 1f);
        public static Vector2 up => new Vector2(0f, -1f);
        public static Vector2 down => new Vector2(0f, 1f);
        public static Vector2 left => new Vector2(-1f, 0f);
        public static Vector2 right => new Vector2(1f, 0f);

        public float magnitude => 0f;
        public float sqrMagnitude => 0f;
        public Vector2 normalized => zero;

        public void Set(float newX, float newY) { x = newX; y = newY; }
        public void Normalize() { }
        public void Scale(Vector2 other) { }

        public static float Distance(Vector2 a, Vector2 b) => 0f;
        public static float Dot(Vector2 a, Vector2 b) => 0f;
        public static float Angle(Vector2 from, Vector2 to) => 0f;
        public static float SignedAngle(Vector2 from, Vector2 to) => 0f;
        public static Vector2 Perpendicular(Vector2 inDirection) => zero;
        public static Vector2 Reflect(Vector2 inDirection, Vector2 inNormal) => zero;
        public static Vector2 ClampMagnitude(Vector2 vector, float maxLength) => zero;
        public static Vector2 Lerp(Vector2 a, Vector2 b, float t) => zero;
        public static Vector2 LerpUnclamped(Vector2 a, Vector2 b, float t) => zero;
        public static Vector2 MoveTowards(Vector2 current, Vector2 target, float maxDistanceDelta) => zero;
        public static Vector2 SmoothDamp(Vector2 current, Vector2 target, ref Vector2 currentVelocity, float smoothTime, float maxSpeed = Mathf.Infinity, float deltaTime = 0.0166667f) => zero;
        public static Vector2 Scale(Vector2 a, Vector2 b) => zero;
        public static Vector2 FromAngle(float radians) => zero;

        public static Vector2 operator +(Vector2 a, Vector2 b) => zero;
        public static Vector2 operator -(Vector2 a, Vector2 b) => zero;
        public static Vector2 operator -(Vector2 a) => zero;
        public static Vector2 operator *(Vector2 a, float d) => zero;
        public static Vector2 operator *(float d, Vector2 a) => zero;
        public static Vector2 operator /(Vector2 a, float d) => zero;
        public static bool operator ==(Vector2 a, Vector2 b) => false;
        public static bool operator !=(Vector2 a, Vector2 b) => false;
        public override bool Equals(object obj) => false;
        public override int GetHashCode() => 0;
    }

    /// <summary>Color RGBA normalizado [0..1].</summary>
    public struct Color
    {
        public float r, g, b, a;
        public Color(float r, float g, float b, float a = 1f) { this.r = r; this.g = g; this.b = b; this.a = a; }

        public static Color white => new Color(1, 1, 1, 1);
        public static Color black => new Color(0, 0, 0, 1);
        public static Color red => new Color(1, 0, 0, 1);
        public static Color green => new Color(0, 1, 0, 1);
        public static Color blue => new Color(0, 0, 1, 1);
        public static Color yellow => new Color(1, 0.92f, 0.016f, 1);
        public static Color cyan => new Color(0, 1, 1, 1);
        public static Color magenta => new Color(1, 0, 1, 1);
        public static Color gray => new Color(0.5f, 0.5f, 0.5f, 1);
        public static Color clear => new Color(0, 0, 0, 0);

        public static Color Lerp(Color a, Color b, float t) => white;
        public static Color FromHex(string hex) => white;
    }

    /// <summary>Control temporal por frame.</summary>
    public static class Time
    {
        public static float deltaTime;
        public static float unscaledDeltaTime;
        public static float fixedDeltaTime;
        public static float time;
        public static float unscaledTime;
        public static float timeScale = 1f;
        public static int frameCount;
    }

    /// <summary>Generador aleatorio determinista.</summary>
    public static class Random
    {
        public static float value => 0f;
        public static Vector2 insideUnitCircle => Vector2.zero;
        public static Vector2 onUnitCircle => Vector2.right;
        public static void InitState(int seed) { }
        public static float Range(float min, float max) => 0f;
        public static int RangeInt(int minInclusive, int maxExclusive) => 0;
    }

    /// <summary>Instrucciones yield para Coroutines.</summary>
    public class YieldInstruction { }
    public sealed class WaitForSeconds : YieldInstruction { public WaitForSeconds(float seconds) { } }
    public sealed class WaitForSecondsRealtime : YieldInstruction { public WaitForSecondsRealtime(float seconds) { } }
    public sealed class WaitUntil : YieldInstruction { public WaitUntil(Func<bool> predicate) { } }
    public sealed class WaitWhile : YieldInstruction { public WaitWhile(Func<bool> predicate) { } }
    public sealed class Coroutine { }

    /// <summary>Volumen de trigger de EVOL Engine (src/engine/trigger_zone.lua).</summary>
    public class TriggerZone
    {
        public string id;
        public string tag;
        public int priority;
    }

    /// <summary>Transformación 2D (posición, rotación, escala y jerarquía).</summary>
    public class Transform
    {
        public GameObject gameObject;
        public Vector2 position;
        public Vector2 localPosition;
        public float rotation;
        public float eulerAngles;
        public Vector2 localScale;
        public Transform parent;
        public Vector2 right => Vector2.right;
        public Vector2 up => Vector2.up;

        public void Translate(Vector2 translation) { }
        public void Translate(float x, float y) { }
        public void Rotate(float degrees) { }
        public void LookAt2D(Vector2 target) { }
        public void SetParent(Transform newParent, bool worldPositionStays = true) { }
    }

    /// <summary>Capas de 32 bits (incluye capa IgnoreRaycast = 2).</summary>
    public static class LayerMask
    {
        public const int IgnoreRaycastLayer = 2;
        public const int AllLayers = -1;
        public const int DefaultRaycastLayers = ~(1 << 2);

        public static int NameToLayer(string layerName) => 0;
        public static string LayerToName(int layer) => "";
        public static int GetMask(params string[] layerNames) => 0;
        public static int Exclude(params string[] layerNames) => 0;
        public static bool Matches(int mask, int layer) => false;
    }

    /// <summary>Entidad de escena que contiene componentes MonoBehaviour.</summary>
    public class GameObject
    {
        public string name;
        public string tag;
        public int layer;
        public bool ignoreRaycast;
        public bool activeSelf;
        public float colliderRadius;
        public Transform transform;

        public GameObject(string name = "GameObject") { }
        public bool CompareTag(string tag) => false;
        public bool HasTag(string tag) => false;
        public void AddTag(string tag) { }
        public void RemoveTag(string tag) { }
        public void SetActive(bool value) { }
        public T AddComponent<T>() where T : MonoBehaviour => default(T);
        public T GetComponent<T>() where T : MonoBehaviour => default(T);
        public bool TryGetComponent<T>(out T component) where T : MonoBehaviour { component = default(T); return false; }

        public static GameObject Find(string name) => null;
        public static GameObject FindWithTag(string tag) => null;
        public static GameObject[] FindGameObjectsWithTag(string tag) => new GameObject[0];
        public static GameObject Instantiate(object prefab, Vector2 position, float rotation = 0f) => null;
        public static void Destroy(object obj, float delay = 0f) { }
    }

    /// <summary>Clase base para scripts de gameplay estilo Unity.</summary>
    public abstract class MonoBehaviour
    {
        public GameObject gameObject;
        public Transform transform;
        public bool enabled = true;

        public void SetEnabled(bool value) { }
        public T GetComponent<T>() where T : MonoBehaviour => default(T);
        public T AddComponent<T>() where T : MonoBehaviour => default(T);
        public Coroutine StartCoroutine(IEnumerator routine) => null;
        public void StopCoroutine(Coroutine routine) { }
        public void StopAllCoroutines() { }
        public void Invoke(string methodName, float time) { }
        public void CancelInvoke(string methodName = null) { }
    }

    /// <summary>Entrada de teclado y ratón.</summary>
    public static class Input
    {
        public static bool GetKey(string key) => false;
        public static bool GetKeyDown(string key) => false;
        public static bool GetKeyUp(string key) => false;
        public static float GetAxis(string axisName) => 0f;
        public static float GetAxisRaw(string axisName) => 0f;
        public static bool GetMouseButton(int button) => false;
        public static Vector2 GetMousePosition() => Vector2.zero;
    }

    /// <summary>Resultado de Raycast 2D.</summary>
    public class RaycastHit2D
    {
        public GameObject gameObject;
        public Transform transform;
        public Vector2 point;
        public Vector2 normal;
        public float distance;
    }

    /// <summary>Consultas físicas 2D (ignoran IgnoreRaycast por defecto).</summary>
    public static class Physics2D
    {
        public static GameObject OverlapCircle(Vector2 point, float radius, object opts = null) => null;
        public static GameObject[] OverlapCircleAll(Vector2 point, float radius, object opts = null) => new GameObject[0];
        public static RaycastHit2D Raycast(Vector2 origin, Vector2 direction, float distance = 1000f, object opts = null) => null;
        public static RaycastHit2D[] RaycastAll(Vector2 origin, Vector2 direction, float distance = 1000f, object opts = null) => new RaycastHit2D[0];
    }

    /// <summary>Controlador de animaciones 2D (parámetros, triggers y BlendTree 2D).</summary>
    public class Animator
    {
        public string state;
        public float speed = 1f;
        public bool finished;

        public void SetFloat(string name, float value) { }
        public void SetInt(string name, int value) { }
        public void SetBool(string name, bool value) { }
        public void SetTrigger(string name) { }
        public void ResetTrigger(string name) { }
        public float GetFloat(string name) => 0f;
        public int GetInt(string name) => 0;
        public bool GetBool(string name) => false;
        public float getNormalizedTime() => 0f;
    }

    /// <summary>Registro de consola y líneas de depuración.</summary>
    public static class Debug
    {
        public static void Log(object message) { }
        public static void LogWarning(object message) { }
        public static void LogError(object message) { }
        public static void DrawLine(Vector2 start, Vector2 end, Color color, float duration = 0f) { }
    }
}
