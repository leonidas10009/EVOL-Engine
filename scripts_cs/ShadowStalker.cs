using EvolEngine;
using System.Collections;

public class ShadowStalker : MonoBehaviour
{
    public float moveSpeed = 120f;
    public float aggroRadius = 260f;
    public Vector2[] waypoints = new Vector2[] { new Vector2(0f, 0f), new Vector2(100f, 0f) };

    private int currentWaypoint = 0;
    private Transform player = null;
    public bool isStunned = false;
    public bool isChasing = false;

    void Start()
    {
        var playerObj = GameObject.FindWithTag("Player");
        if (playerObj != null)
        {
            player = playerObj.transform;
        }
    }

    void Update()
    {
        if (isStunned || player == null)
        {
            return;
        }

        float dist = Vector2.Distance(transform.position, player.position);
        isChasing = dist <= aggroRadius;

        Vector2 target = isChasing ? player.position : waypoints[currentWaypoint];
        transform.position = Vector2.MoveTowards(
            transform.position,
            target,
            moveSpeed * Time.deltaTime
        );

        if (!isChasing && Vector2.Distance(transform.position, target) < 8f)
        {
            currentWaypoint = (currentWaypoint + 1) % waypoints.Length;
        }
    }

    public void OnTriggerEnter2D(TriggerZone zone)
    {
        if (zone.tag == "LanternBurst")
        {
            StartCoroutine(StunRoutine(0.1f));
        }
    }

    private IEnumerator StunRoutine(float duration)
    {
        isStunned = true;
        yield return new WaitForSeconds(duration);
        isStunned = false;
    }
}
