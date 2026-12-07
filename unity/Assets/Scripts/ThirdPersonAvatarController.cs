using UnityEngine;

namespace AvatarDressUp
{
    /// <summary>
    /// 竖屏第三人称漫游：底部左侧摇杆走动，上半屏拖动转视角。
    /// GTA 式自由移动的最小实现；正式项目建议换成 Cinemachine + 新输入系统。
    /// </summary>
    [RequireComponent(typeof(CharacterController))]
    public class ThirdPersonAvatarController : MonoBehaviour
    {
        public Camera followCamera;
        public Animator animator;
        public float walkSpeed = 2.1f;
        public float runSpeed = 3.4f;
        public float turnSpeed = 0.005f;
        public float distance = 4.6f;
        public float viewShift = 0.62f;   // 相机与注视点同步下移，人落在 3D 视口上部
        public float pitch = 0.26f;

        float _yaw = 0.35f;
        Vector2 _move = Vector2.zero;
        int _joyFinger = -1;
        int _lookFinger = -1;
        Vector2 _lastLook;
        Vector2 _joyCenter;
        bool _boost;
        CharacterController _cc;

        void Awake()
        {
            _cc = GetComponent<CharacterController>();
            if (animator == null) animator = GetComponent<Animator>();
            _joyCenter = new Vector2(Screen.width * 0.13f, Screen.height * 0.09f);
        }

        void Update()
        {
            _joyCenter = new Vector2(Screen.width * 0.09f, Screen.height * 0.82f);
            bool moving = _move.magnitude > 0.12f;

#if UNITY_EDITOR || UNITY_STANDALONE
            float h = Input.GetAxisRaw("Horizontal");
            float v = Input.GetAxisRaw("Vertical");
            if (Mathf.Abs(h) + Mathf.Abs(v) > 0.01f) _move = new Vector2(h, v);
            _boost = Input.GetKey(KeyCode.LeftShift);
#else
            foreach (Touch t in Input.touches)
            {
                if (t.phase == TouchPhase.Began)
                {
                    // 竖屏：底部 22% 且左侧 30% 是摇杆；上半屏(从下算 36%~92%)才转视角
                    if (t.position.x < Screen.width * 0.30f && t.position.y < Screen.height * 0.22f)
                        _joyFinger = t.fingerId;
                    else if (t.position.y > Screen.height * 0.36f && t.position.y < Screen.height * 0.92f)
                    {
                        _lookFinger = t.fingerId;
                        _lastLook = t.position;
                    }
                }
                else if (t.phase == TouchPhase.Moved || t.phase == TouchPhase.Stationary)
                {
                    if (t.fingerId == _joyFinger)
                        _move = Vector2.ClampMagnitude((t.position - _joyCenter) / (Screen.width * 0.08f), 1f);
                    else if (t.fingerId == _lookFinger)
                    {
                        _yaw -= (t.position.x - _lastLook.x) * turnSpeed;
                        pitch = Mathf.Clamp(pitch + (t.position.y - _lastLook.y) * 0.003f, -0.05f, 0.70f);
                        _lastLook = t.position;
                    }
                }
                else if (t.phase == TouchPhase.Ended || t.phase == TouchPhase.Canceled)
                {
                    if (t.fingerId == _joyFinger) { _joyFinger = -1; _move = Vector2.zero; }
                    if (t.fingerId == _lookFinger) _lookFinger = -1;
                }
            }
#endif
            moving = _move.magnitude > 0.12f;
            float speed = _boost ? runSpeed : walkSpeed;
            var fwd = new Vector3(-Mathf.Sin(_yaw), 0, -Mathf.Cos(_yaw));
            var right = new Vector3(Mathf.Cos(_yaw), 0, -Mathf.Sin(_yaw));
            var dir = (fwd * _move.y + right * _move.x).normalized;
            if (moving)
            {
                _cc.Move(dir * speed * Time.deltaTime);
                transform.rotation = Quaternion.Slerp(transform.rotation,
                    Quaternion.Euler(0, Mathf.Atan2(dir.x, dir.z) * Mathf.Rad2Deg, 0), 0.18f);
            }
            if (animator != null)
            {
                animator.SetBool("Walk", moving && !_boost);
                animator.SetBool("Run", moving && _boost);
            }

            if (followCamera != null)
            {
                var target = transform.position + Vector3.up * (1.15f - viewShift);
                float horiz = distance * Mathf.Cos(pitch);
                followCamera.transform.position = target + new Vector3(
                    Mathf.Sin(_yaw) * horiz, Mathf.Sin(pitch) * distance + 0.45f, Mathf.Cos(_yaw) * horiz);
                followCamera.transform.LookAt(target + Vector3.up * 0.25f);
            }
        }

        public void ToggleBoost() { _boost = !_boost; }
    }
}
