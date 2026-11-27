import rasmara.scene
import rasmara.maths

fn test_camera_orbit() {
	mut c := scene.default_camera3d()
	c.target = maths.Vec3{}
	c.orbit(0, 0, 5)
	len := c.position.x * c.position.x + c.position.y * c.position.y + c.position.z * c.position.z
	assert len > 24.9 && len < 25.1
}

fn test_camera_orbit_by() {
	mut c := scene.default_camera3d()
	c.orbit_by(10, 0, 0)
	assert true
}
