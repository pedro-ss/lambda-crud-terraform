import { createTask } from "./src/createTask.js";
import { getTask } from "./src/getTask.js";
import { updateTask } from "./src/updateTask.js";
import { deleteTask } from "./src/deleteTask.js";
import { listTasks } from "./src/listTasks.js";

export const handler = async (event) => {
  try {
    const { httpMethod, pathParameters, body } = event;

    switch (httpMethod) {
      case "POST":
        return response(201, await createTask(JSON.parse(body)));

      case "GET":
        if (pathParameters?.id)
          return response(200, await getTask(pathParameters.id));
        return response(200, await listTasks());

      case "PUT":
        return response(
          200,
          await updateTask(pathParameters.id, JSON.parse(body))
        );

      case "DELETE":
        return response(200, await deleteTask(pathParameters.id));

      default:
        return response(400, { message: "Unsupported method" });
    }
  } catch (err) {
    console.error(err);
    return response(500, { message: "Internal server error", error: err.message });
  }
};

const response = (statusCode, body) => ({
  statusCode,
  headers: { "Content-Type": "application/json" },
  body: JSON.stringify(body)
});
